# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# s[j] = sum_i A[i*m+j] * r[i]      (A^T * r)
# q[i] = sum_j A[i*m+j] * p[j]      (A * p)
#
# Args (SysV):
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   [rsp+8] (on entry) = r  (7th argument, passed on stack)

    .text
    .globl bicg
    .type bicg, @function
bicg:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # 5 pushes => 40 bytes pushed. 7th arg (r) was at [rsp0+8] at entry,
    # rsp0 = current_rsp + 40, so r is at [current_rsp + 48].
    mov     48(%rsp), %rbx      # rbx = r pointer

    mov     %rdi, %r10          # r10 = m
    mov     %rsi, %r11          # r11 = n
    mov     %rdx, %r12          # r12 = A
    mov     %rcx, %r13          # r13 = s
    mov     %r8,  %r14          # r14 = q
    mov     %r9,  %r15          # r15 = p

    # ---------------------------------------------------------------
    # Zero out s[0..m-1]
    # ---------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %r10, %rax          # rax = m
    mov     %rax, %rdx
    and     $-4, %rdx           # rdx = m rounded down to multiple of 4
    xor     %rcx, %rcx          # rcx = j = 0
.zero_vec:
    cmp     %rdx, %rcx
    jge     .zero_tail
    vmovupd %ymm0, (%r13,%rcx,8)
    add     $4, %rcx
    jmp     .zero_vec
.zero_tail:
    cmp     %rax, %rcx
    jge     .zero_done
    vmovsd  %xmm0, (%r13,%rcx,8)
    inc     %rcx
    jmp     .zero_tail
.zero_done:

    # ---------------------------------------------------------------
    # Main loop over rows i = 0 .. n-1
    # ---------------------------------------------------------------
    xor     %rsi, %rsi          # rsi = i = 0
.row_loop:
    cmp     %r11, %rsi
    jge     .end

    mov     %rsi, %rax
    imul    %r10, %rax          # rax = i*m
    lea     (%r12,%rax,8), %rdi # rdi = row pointer A + i*m

    vmovsd  (%rbx,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1   # ymm1 = r[i] broadcast to 4 lanes

    vxorpd  %ymm2, %ymm2, %ymm2 # dot-product accumulator for q[i]

    mov     %r10, %rax          # rax = m
    mov     %rax, %rdx
    and     $-4, %rdx           # rdx = vector limit
    xor     %rcx, %rcx          # rcx = j = 0

.col_vec:
    cmp     %rdx, %rcx
    jge     .col_reduce

    vmovupd (%rdi,%rcx,8), %ymm3   # A[i][j..j+3]
    vmovupd (%r15,%rcx,8), %ymm4   # p[j..j+3]

    vmulpd  %ymm4, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2     # accumulate dot product

    vmovupd (%r13,%rcx,8), %ymm6    # s[j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rcx,8)

    add     $4, %rcx
    jmp     .col_vec

.col_reduce:
    # horizontal-sum ymm2 (4 doubles) into scalar xmm2
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

.col_tail:
    cmp     %rax, %rcx
    jge     .col_done

    vmovsd  (%rdi,%rcx,8), %xmm3    # A[i][j]
    vmovsd  (%r15,%rcx,8), %xmm4    # p[j]

    vmulsd  %xmm4, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2      # accumulate into dot sum

    vmovsd  (%r13,%rcx,8), %xmm6     # s[j]
    vmulsd  %xmm1, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r13,%rcx,8)

    inc     %rcx
    jmp     .col_tail

.col_done:
    vmovsd  %xmm2, (%r14,%rsi,8)     # q[i] = sum

    inc     %rsi
    jmp     .row_loop

.end:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size bicg, .-bicg
