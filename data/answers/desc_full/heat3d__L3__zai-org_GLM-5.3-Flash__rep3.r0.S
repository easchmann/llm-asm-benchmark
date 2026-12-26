# heat3d(long tsteps, long n, double *A, double *B)
#
# 7-point 3D heat stencil:
#   dst[k] = 0.25*src[k] + 0.125*( src[k-1] + src[k+1]
#                                 + src[j-1] + src[j+1]
#                                 + src[i-1] + src[i+1] )
# applied on all interior points (1 <= i,j,k <= n-2).
# Two passes per timestep: A->B, then B->A. Boundaries untouched.
#
# Vectorized with AVX (4 doubles) along the fastest axis (k),
# with a scalar (SSE-scalar) leftover loop for (n-2) % 4 points.
# All loop bounds are computed at runtime; no assumptions on n.

    .text
    .globl  heat3d
    .type   heat3d, @function

heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rsi, %r14          # r14 = n (kept across all passes)
    lea     (%rdi,%rdi), %r15   # r15 = 2*tsteps total stencil passes
    mov     %rdx, %r12          # r12 = A
    mov     %rcx, %r13          # r13 = B

.Ltop:
    # pick src/dst for this pass: even remaining count -> A->B, odd -> B->A
    mov     %r12, %rbx
    mov     %r13, %rbp
    testb   $1, %r15b
    jz      .Lgo
    mov     %r13, %rbx
    mov     %r12, %rbp
.Lgo:
    # ---------------- kernel: src = %rbx, dst = %rbp, n = %r14 -------------
    mov     %r14, %rdx
    shl     $3, %rdx            # rdx = row stride    (bytes)  = 8n
    mov     %rdx, %rax
    imul    %r14, %rax          # rax = plane stride  (bytes)  = 8n^2
    mov     %rax, %rsi          # rsi = plane stride
    mov     %rax, %r10
    imul    %r14, %r10          # r10 = plane stride * n
    sub     %rsi, %r10          # r10 = plane stride * (n-1)
    add     %rbx, %r10          # r10 = one-past last centered plane (i bound)
    lea     (%rbx,%rsi), %r8    # r8  = src + plane stride  (first plane, i=1)
    sub     %rbx, %rbp          # rbp = dst - src  (constant offset delta)
    mov     %rbp, %rbx          # rbx = delta (dst - src)
    vmovapd c125(%rip), %ymm14  # ymm14 = { 0.125 x4 }
    vmovapd c25(%rip),  %ymm15  # ymm15 = { 0.25  x4 }

.Lplane:                        # r8 = src base of centered plane i
    lea     (%r8,%rsi), %rbp    # j bound = plane base + (n-1)*row stride
    sub     %rdx, %rbp
    lea     (%r8,%rdx), %r11    # r11 = src row base, j = 1
.Lrow:
    lea     8(%r11), %r9        # r9 = walking src pointer at k = 1
    mov     %r14, %rcx
    sub     $2, %rcx            # rcx = n-2
    shr     $2, %rcx            # rcx = number of full 4-element blocks
    shl     $5, %rcx            # rcx = 32 * block count
    add     %r9, %rcx           # rcx = end pointer of vector loop
    cmp     %rcx, %r9
    jae     .Lrem

.Lvloop:
    vmovupd (%r9),      %ymm0  # center elements k..k+3
    vmovupd -8(%r9),    %ymm1  # k-1 block   (elements k-1..k+2)
    vmovupd 8(%r9),     %ymm2  # k+1 block   (elements k+1..k+4)
    lea     (%r9,%rdx), %rax
    vmovupd (%rax),     %ymm3  # j+1 block
    mov     %r9, %rax
    sub     %rdx, %rax
    vmovupd (%rax),     %ymm4  # j-1 block
    lea     (%r9,%rsi), %rax
    vmovupd (%rax),     %ymm5  # i+1 block
    mov     %r9, %rax
    sub     %rsi, %rax
    vmovupd (%rax),     %ymm6  # i-1 block
    vaddpd  %ymm2, %ymm1, %ymm1   # (k-1) + (k+1)
    vaddpd  %ymm4, %ymm3, %ymm3   # (j-1) + (j+1)
    vaddpd  %ymm6, %ymm5, %ymm5   # (i-1) + (i+1)
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1   # ymm1 = sum of 6 neighbours
    vmulpd  %ymm14, %ymm1, %ymm1  # * 0.125
    vmulpd  %ymm15, %ymm0, %ymm0  # center * 0.25
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rbx)     # store into dst at same k
    add     $32, %r9
    cmp     %rcx, %r9
    jb      .Lvloop

.Lrem:
    mov     %r14, %rcx
    sub     $2, %rcx
    and     $3, %rcx            # leftover count = (n-2) % 4
    jz      .Lrownext
.Lsloop:
    vmovsd  (%r9),      %xmm0   # center
    vmovsd  -8(%r9),    %xmm1
    vaddsd  8(%r9), %xmm1, %xmm1  # + (k+1)
    vmovsd  (%r9,%rdx), %xmm2    # (j+1)
    vaddsd  (%r9,%rsi), %xmm2, %xmm2  # + (i+1)
    mov     %r9, %rax
    sub     %rdx, %rax
    vaddsd  (%rax), %xmm2, %xmm2  # + (j-1)
    mov     %r9, %rax
    sub     %rsi, %rax
    vaddsd  (%rax), %xmm2, %xmm2  # + (i-1)
    vaddsd  %xmm2, %xmm1, %xmm1   # sum of 6 neighbours
    vmulsd  %xmm14, %xmm1, %xmm1  # * 0.125
    vmulsd  %xmm15, %xmm0, %xmm0  # center * 0.25
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rbx)     # store into dst
    add     $8, %r9
    dec     %rcx
    jnz     .Lsloop

.Lrownext:
    add     %rdx, %r11          # next j row
    cmp     %rbp, %r11
    jb      .Lrow
    add     %rsi, %r8           # next i plane
    cmp     %r10, %r8
    jb      .Lplane
    # ----------------------- end of kernel -------------------------------

    dec     %r15
    jnz     .Ltop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   heat3d, .-heat3d

    .section .rodata
    .align 32
c125:
    .double 0.125, 0.125, 0.125, 0.125
    .align 32
c25:
    .double 0.25, 0.25, 0.25, 0.25
