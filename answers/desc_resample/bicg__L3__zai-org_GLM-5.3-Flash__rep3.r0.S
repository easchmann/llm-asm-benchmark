    .text
    .globl  bicg
    .type   bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
#
# Computes:
#   s[j] = sum_i A[i][j] * r[i]        (A^T * r)
#   q[i] = sum_j A[i][j] * p[j]        (A * p)
#
# Strategy: zero s first, then for each row i:
#   - broadcast r[i], scale the row and add into s (vectorized)
#   - dot the row with p, accumulating into ymm0, then store q[i]
# Row processed in 4-double AVX blocks plus a scalar tail.
bicg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12          # r12 = m
    mov     %rsi, %rbp          # rbp = n (row counter)
    mov     %rdx, %rbx          # rbx = A (current row base)
    mov     %rcx, %r13          # r13 = s
    mov     %r8,  %r14          # r14 = q
    mov     %r9,  %rdx          # rdx = p
    mov     56(%rsp), %r15      # r15 = r  (8 + 48 bytes of pushes)

    # ---- zero s (m doubles) ---------------------------------------------
    vxorps  %ymm5, %ymm5, %ymm5
    mov     %r12, %rcx
    shl     $3, %rcx            # total bytes = 8*m
    xor     %eax, %eax
.Lzero_vec:
    cmp     $32, %rcx
    jb      .Lzero_tail
    vmovupd %ymm5, (%r13,%rax)
    add     $32, %rax
    sub     $32, %rcx
    jmp     .Lzero_vec
.Lzero_tail:
    test    %rcx, %rcx
    jz      .Lzero_done
    vmovsd  %xmm5, (%r13,%rax)
    add     $8, %rax
    sub     $8, %rcx
    jmp     .Lzero_tail
.Lzero_done:

    # ---- main loop over rows --------------------------------------------
.Lrow:
    vbroadcastsd (%r15), %ymm15 # ymm15 = r[i] in all lanes
    add     $8, %r15
    vxorpd  %ymm0, %ymm0, %ymm0 # dot-product accumulator (q[i])

    # full 4-double blocks: rax = byte offset, rcx = full-block limit
    mov     %r12, %rcx
    shl     $3, %rcx            # row length in bytes
    mov     %rcx, %r10          # r10 = total bytes (tail limit)
    and     $-32, %rcx          # rcx = bytes covered by full blocks
    xor     %eax, %eax
    test    %rcx, %rcx
    jz      .Lrow_tail
.Lvec_loop:
    vmovupd (%rbx,%rax), %ymm1          # ymm1 = A[i][j .. j+3]
    vmulpd  %ymm15, %ymm1, %ymm2        # ymm2 = A * r[i]
    vaddpd  %ymm2, (%r13,%rax), %ymm2   # s[j..j+3] + A*r[i]
    vmovupd %ymm2, (%r13,%rax)          # store back to s
    vmulpd  (%rdx,%rax), %ymm1, %ymm3   # ymm3 = A * p[j..j+3]
    vaddpd  %ymm3, %ymm0, %ymm0         # accumulate dot product
    add     $32, %rax
    cmp     %rcx, %rax
    jb      .Lvec_loop

.Lrow_tail:
    cmp     %r10, %rax
    jae     .Lrow_end
.Ltail_loop:
    vmovsd  (%rbx,%rax), %xmm1          # a = A[i][j]
    vmulsd  %xmm15, %xmm1, %xmm2        # a * r[i]
    vaddsd  %xmm2, (%r13,%rax), %xmm2   # s[j] + ...
    vmovsd  %xmm2, (%r13,%rax)
    vmulsd  (%rdx,%rax), %xmm1, %xmm3   # a * p[j]
    vaddsd  %xmm3, %xmm0, %xmm0
    add     $8, %rax
    cmp     %r10, %rax
    jb      .Ltail_loop

.Lrow_end:
    # horizontal sum of ymm0 -> store q[i]
    vextractf128 $1, %ymm0, %xmm1       # xmm1 = [d2, d3]
    vaddpd  %xmm1, %xmm0, %xmm0         # xmm0 = [d0+d2, d1+d3]
    vpermilpd $1, %xmm0, %xmm1          # xmm1 = [d1+d3, ...]
    vaddsd  %xmm1, %xmm0, %xmm0         # total sum in low lane
    vmovsd  %xmm0, (%r14)
    add     $8, %r14

    lea     (%rbx,%r12,8), %rbx         # advance A to next row
    dec     %rbp
    jnz     .Lrow

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
