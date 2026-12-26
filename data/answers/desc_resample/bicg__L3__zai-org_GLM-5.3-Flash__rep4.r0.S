# bicg: s = A^T * r,  q = A * p
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# A is n x m row-major: A[i*m + j]
# s[j] = sum_i A[i*m+j] * r[i]
# q[i] = sum_j A[i*m+j] * p[j]

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Arguments (System V):
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+56] = r
    mov     %rdi, %r12              # r12 = m
    mov     %rsi, %r13              # r13 = n (row counter)
    mov     %rdx, %r14              # r14 = A (current row pointer)
    mov     %r8,  %r15              # r15 = q write pointer
    mov     %r9,  %rbp              # rbp = p base pointer
    mov     %rcx, %r11              # r11 = s base pointer
    mov     56(%rsp), %rdx          # rdx = r vector pointer

    # ---------------- zero s (m doubles) ----------------
    vpxor   %xmm0, %xmm0, %xmm0
    mov     %r12, %rax              # element count
    mov     %r11, %rcx
.Lzero_vec:
    cmp     $4, %rax
    jb      .Lzero_tail
    vmovupd %ymm0, (%rcx)
    add     $32, %rcx
    sub     $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    test    %rax, %rax
    jz      .Lzero_done
    vmovsd  %xmm0, (%rcx)
    add     $8, %rcx
    dec     %rax
    jmp     .Lzero_tail
.Lzero_done:

    # ---------------- main loop over rows i = 0..n-1 ----------------
.Lrow_loop:
    mov     %r11, %rcx              # reset s pointer to base
    mov     %rbp, %rbx              # reset p pointer to base
    mov     %r12, %rax
    mov     %rax, %r10
    shr     $2, %rax                # number of 4-element vector iterations
    and     $3, %r10                # scalar tail count
    vbroadcastsd (%rdx), %ymm4     # ymm4 = r[i] broadcast
    vpxor   %ymm5, %ymm5, %ymm5     # q accumulator (vector part)
    vpxor   %xmm6, %xmm6, %xmm6     # q accumulator (scalar tail part)

    test    %rax, %rax
    jz      .Ltail

.Lvec_loop:
    # s[j..j+3] += r[i] * A[i][j..j+3]
    vmovupd (%r14), %ymm0           # A row segment
    vmulpd  %ymm4, %ymm0, %ymm1     # A * r[i]
    vmovupd (%rcx), %ymm2           # current s segment
    vaddpd  %ymm2, %ymm1, %ymm1     # + s
    vmovupd %ymm1, (%rcx)           # store back
    # q_acc += A[i][j..j+3] * p[j..j+3]
    vmovupd (%rbx), %ymm3           # p segment
    vmulpd  %ymm3, %ymm0, %ymm1     # A * p
    vaddpd  %ymm1, %ymm5, %ymm5
    add     $32, %rcx
    add     $32, %rbx
    add     $32, %r14
    dec     %rax
    jnz     .Lvec_loop

.Ltail:
    test    %r10, %r10
    jz      .Lrow_end
.Ltail_loop:
    # scalar tail: s[j] += r[i]*A[i][j]; q_acc += A[i][j]*p[j]
    vmovsd  (%r14), %xmm0           # A element
    vmulsd  %xmm4, %xmm0, %xmm1     # A * r[i]
    vmovsd  (%rcx), %xmm2           # s[j]
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx)           # s[j] = s[j] + A*r[i]
    vmovsd  (%rbx), %xmm3           # p[j]
    vmulsd  %xmm3, %xmm0, %xmm0     # A * p[j]
    vaddsd  %xmm0, %xmm6, %xmm6
    add     $8, %rcx
    add     $8, %rbx
    add     $8, %r14
    dec     %r10
    jnz     .Ltail_loop

.Lrow_end:
    # q[i] = horizontal sum of ymm5 + scalar tail
    vextractf128 $1, %ymm5, %xmm0
    vaddpd  %xmm5, %xmm0, %xmm0     # low halves summed
    vhaddpd %xmm0, %xmm0, %xmm0     # total in lane 0
    vaddsd  %xmm6, %xmm0, %xmm0     # add scalar tail
    vmovsd  %xmm0, (%r15)           # store q[i]
    add     $8, %r15
    add     $8, %rdx                # advance r pointer
    dec     %r13
    jnz     .Lrow_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   bicg, .-bicg
