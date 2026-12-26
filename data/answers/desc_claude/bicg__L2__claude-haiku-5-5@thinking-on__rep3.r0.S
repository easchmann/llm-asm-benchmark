# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# s[j] = sum_i A[i*m+j] * r[i]     (s = A^T r)
# q[i] = sum_j A[i*m+j] * p[j]     (q = A p)
#
# Both results are computed in one pass over A. s is zeroed first, then
# each row i of A is streamed once: its contribution is added to s
# (scaled by r[i]) and its dot product with p gives q[i]. The inner loop
# uses AVX (4 doubles per step) with a scalar tail. FMA is not used,
# since it is not in the allowed instruction set.
#
# Register use:
#   rdi = m, rsi = n (row count, counted down), rdx = row pointer into A,
#   rcx = s, r8 = q pointer, r9 = p, r10 = r pointer,
#   rbx = m rounded down to a multiple of 4, r13 = row stride in bytes,
#   rax = column index j.

    .text
    .globl bicg
    .type  bicg, @function

bicg:
    mov     8(%rsp), %r10              # 7th argument: r (read before pushes)

    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx
    and     $-4, %rbx                  # rbx = m & ~3
    mov     %rdi, %r13
    shl     $3, %r13                   # r13 = m * 8 (row stride in bytes)

    # ---- zero s[0..m-1] ----
    xor     %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero_vec:
    cmp     %rbx, %rax
    jge     .Lzero_tail
    vmovupd %ymm0, (%rcx,%rax,8)
    add     $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmp     %rdi, %rax
    jge     .Lzero_done
    movq    $0, (%rcx,%rax,8)
    inc     %rax
    jmp     .Lzero_tail
.Lzero_done:

    # ---- main loop over rows of A ----
    mov     %rsi, %r11                 # r11 = remaining rows (n >= 1)
.Lrow:
    vbroadcastsd (%r10), %ymm1         # ri = r[i], broadcast
    add     $8, %r10

    vxorpd  %ymm2, %ymm2, %ymm2        # 4-lane accumulator for q[i]
    xor     %eax, %eax                 # j = 0

.Lcol_vec:
    cmp     %rbx, %rax
    jge     .Lcol_reduce
    vmovupd (%rdx,%rax,8), %ymm3       # A[i][j..j+3]

    # s[j..j+3] += ri * A[i][j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm5
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)

    # q[i] partial += A[i][j..j+3] * p[j..j+3]
    vmovupd (%r9,%rax,8), %ymm6
    vmulpd  %ymm6, %ymm3, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2

    add     $4, %rax
    jmp     .Lcol_vec

.Lcol_reduce:
    # horizontal sum of the 4 lanes of ymm2 into lane 0 of xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

.Lcol_scalar:
    cmp     %rdi, %rax
    jge     .Lcol_end
    vmovsd  (%rdx,%rax,8), %xmm3       # A[i][j]

    # s[j] += ri * A[i][j]
    vmulsd  %xmm1, %xmm3, %xmm5
    vaddsd  (%rcx,%rax,8), %xmm5, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)

    # q[i] += A[i][j] * p[j]
    vmulsd  (%r9,%rax,8), %xmm3, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2

    inc     %rax
    jmp     .Lcol_scalar

.Lcol_end:
    vmovsd  %xmm2, (%r8)               # q[i] = accumulated dot product
    add     $8, %r8
    add     %r13, %rdx                 # advance A to the next row
    dec     %r11
    jnz     .Lrow

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
