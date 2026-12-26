# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:
#   s[i] = 0 for i in [0,m)
#   for i in [0,n):
#     q[i] = 0
#     for j in [0,m):
#       s[j] += r[i] * A[i*m + j]
#       q[i] += A[i*m + j] * p[j]
#
# Vectorized per row (i): sweep j accumulating both the q dot product
# and the s update, using AVX (256-bit, 4 doubles), with a scalar tail.
# Only SSE2/AVX encodings (all VEX), no AVX-512, no FMA.

    .text
    .globl  bicg
    .type   bicg, @function
    .balign 16
bicg:
    # args: rdi=m  rsi=n  rdx=A  rcx=s  r8=q  r9=p  [rsp]=ret  [rsp+8]=r
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # after 5 pushes (40 bytes): ret at 40(%rsp), r at 48(%rsp)

    mov     %rdi, %r12              # r12 = m
    mov     %rdx, %r13              # r13 = A row base pointer
    mov     %rcx, %r14              # r14 = s base pointer
    mov     %r9,  %r15              # r15 = p base pointer
    mov     %r8,  %r11              # r11 = q walk pointer
    mov     48(%rsp), %rbx          # rbx = r walk pointer

    vxorps  %ymm0, %ymm0, %ymm0     # zero vector

    # ---------------- zero s[0..m-1] ----------------
    mov     %r14, %rcx              # s walk pointer
    mov     %r12, %r10              # vectorizable length mv = m & ~3
    and     $-4, %r10
    xor     %eax, %eax
.Lzero_vec:
    cmp     %r10, %rax
    jae     .Lzero_tail
    vmovupd %ymm0, (%rcx,%rax,8)    # store 4 zeros
    add     $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    mov     %r10, %rdi
.Lzero_tail_loop:
    cmp     %r12, %rdi
    jae     .Lzero_done
    vmovsd  %xmm0, (%rcx,%rdi,8)    # store scalar zero
    inc     %rdi
    jmp     .Lzero_tail_loop
.Lzero_done:

    # ---------------- main loop over rows i ----------------
.Lrow:
    vbroadcastsd (%rbx), %ymm1      # ymm1 = r[i] in all lanes (low lane = scalar r[i])

    vxorps  %ymm2, %ymm2, %ymm2     # vector accumulator for q[i]
    vxorps  %xmm3, %xmm3, %xmm3     # scalar accumulator for q[i] (tail)

    mov     %r14, %rcx              # s walk pointer (restart each row)
    mov     %r15, %rdx              # p walk pointer
    mov     %r13, %rax              # A row walk pointer
    mov     %r12, %r10
    and     $-4, %r10               # mv = m & ~3
    xor     %edi, %edi              # j = 0

    # vector loop: 4 doubles per iteration: s[j..j+3] += r[i]*A[..]; qacc += A[..]*p[..]
.Linner_vec:
    cmp     %r10, %rdi
    jae     .Ltail
    vmovupd (%rcx,%rdi,8), %ymm4    # s[j..j+3]
    vmovupd (%rax,%rdi,8), %ymm5    # A[i*m+j .. +3]
    vmulpd  %ymm5, %ymm1, %ymm6     # r[i]*A
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rdi,8)    # store s[j..j+3]
    vmovupd (%rdx,%rdi,8), %ymm7    # p[j..j+3]
    vmulpd  %ymm7, %ymm5, %ymm4     # A*p
    vaddpd  %ymm4, %ymm2, %ymm2     # qacc += A*p
    add     $4, %rdi
    jmp     .Linner_vec

    # scalar tail loop for remaining m & 3 elements
.Ltail:
    cmp     %r12, %rdi
    jae     .Lrow_end
    vmovsd  (%rax,%rdi,8), %xmm4    # a = A[i*m+j]
    vmovsd  (%rdx,%rdi,8), %xmm5    # p[j]
    vmulsd  %xmm4, %xmm5, %xmm5     # a*p
    vaddsd  %xmm5, %xmm3, %xmm3     # scalar q acc += a*p
    vmulsd  %xmm1, %xmm4, %xmm4     # a*r[i]
    vmovsd  (%rcx,%rdi,8), %xmm6    # s[j]
    vaddsd  %xmm4, %xmm6, %xmm6     # s[j] += r[i]*A[..]
    vmovsd  %xmm6, (%rcx,%rdi,8)
    inc     %rdi
    jmp     .Ltail

.Lrow_end:
    # q[i] = total_sum(ymm2) + scalar tail (xmm3)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     # low lane = full sum
    vaddsd  %xmm3, %xmm2, %xmm2     # add scalar tail
    vmovsd  %xmm2, (%r11)           # q[i]
    add     $8, %r11                # advance q pointer
    add     $8, %rbx                # advance r pointer
    lea     (%r13,%r12,8), %r13     # advance A row pointer by m*8
    dec     %rsi
    jnz     .Lrow

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   bicg, .-bicg
