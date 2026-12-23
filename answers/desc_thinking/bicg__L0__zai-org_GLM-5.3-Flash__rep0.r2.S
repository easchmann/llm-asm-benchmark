    .text
    .globl  bicg
    .type   bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [stack] = r
bicg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp             # keep stack 16-byte aligned

    mov     %rdi, %r10           # r10 = m
    mov     %rdx, %rbx           # rbx = A (current row pointer, advances)
    mov     %rcx, %r12           # r12 = s
    mov     %r8,  %r13           # r13 = q
    mov     %r9,  %r14           # r14 = p   (save BEFORE r9 is reused!)
    mov     64(%rsp), %r15       # r15 = r  (7th argument:
                                 #   entry rsp R -> ret addr at R, arg7 at R+8;
                                 #   after 6 pushes + sub 8: rsp = R-56, arg at rsp+64)
    mov     %rsi, %r9            # r9 = n (outer loop counter)

    # ---- zero s[0..m-1] -----------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %r12, %rdi
    mov     %r10, %rax
    shr     $2, %rax             # number of 4-element blocks
.Lzblock:
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    dec     %rax
    jne     .Lzblock
    mov     %r10, %rcx
    and     $3, %rcx             # remainder elements
    lea     (%r12, %r10, 8), %rdi  # s + m (walk backwards)
    test    %rcx, %rcx
    jz      .Lzdone
.Lzscale:
    sub     $8, %rdi
    vmovsd  %xmm0, (%rdi)
    dec     %rcx
    jne     .Lzscale
.Lzdone:

    # ---- main loop over i (rows) ---------------------------------------
.Li_loop:
    vbroadcastsd (%r15), %ymm4     # ymm4 = r[i] in all lanes
    vxorpd  %ymm3, %ymm3, %ymm3    # dot-product accumulator (q[i])

    # --- vectorized inner loop: blocks of 4 j's ---
    mov     %r12, %rdi             # walk s
    mov     %r14, %rsi             # walk p
    mov     %r10, %rcx
    shr     $2, %rcx
    jz      .Ljtail
.Ljvec:
    vmovupd (%rbx), %ymm0          # a[0..3]
    vmovupd (%rsi), %ymm1          # p[0..3]
    vmulpd  %ymm1, %ymm0, %ymm6    # a * p
    vaddpd  %ymm6, %ymm3, %ymm3    # dot += a * p
    vmulpd  %ymm4, %ymm0, %ymm2    # a * r[i]
    vmovupd (%rdi), %ymm5          # s[0..3]
    vaddpd  %ymm2, %ymm5, %ymm5    # s += r[i] * a
    vmovupd %ymm5, (%rdi)
    add     $32, %rdi
    add     $32, %rsi
    add     $32, %rbx
    dec     %rcx
    jne     .Ljvec

    # --- scalar tail of inner loop ---
.Ljtail:
    mov     %r10, %rcx
    and     $3, %rcx
    jz      .Ljdone
.Ljscal:
    vmovsd  (%rbx), %xmm0          # a[j]
    vmovsd  (%rsi), %xmm1          # p[j]
    vmulsd  %xmm1, %xmm0, %xmm2    # a[j] * p[j]
    vaddsd  %xmm2, %xmm3, %xmm3    # dot += ...
    vmulsd  %xmm4, %xmm0, %xmm0    # a[j] * r[i]  (xmm4 low lane holds r[i])
    vaddsd  (%rdi), %xmm0, %xmm0   # + s[j]
    vmovsd  %xmm0, (%rdi)          # s[j] = ...
    add     $8, %rdi
    add     $8, %rsi
    add     $8, %rbx
    dec     %rcx
    jne     .Ljscal

.Ljdone:
    # --- horizontal sum of ymm3 -> q[i] ---
    vextractf128 $1, %ymm3, %xmm1  # xmm1 = [s2, s3]
    vaddpd  %xmm1, %xmm3, %xmm3    # xmm3 = [s0+s2, s1+s3]
    vunpckhpd %xmm3, %xmm3, %xmm1  # xmm1 = [s1+s3, s1+s3]
    vaddsd  %xmm1, %xmm3, %xmm3    # xmm3 = total sum
    vmovsd  %xmm3, (%r13)          # q[i] = total

    add     $8, %r13               # next q element
    add     $8, %r15               # next r element
    # rbx already points at the next row of A: it advanced by exactly
    # m*8 bytes during the inner loop (vector blocks + scalar tail).
    dec     %r9
    jne     .Li_loop

    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
