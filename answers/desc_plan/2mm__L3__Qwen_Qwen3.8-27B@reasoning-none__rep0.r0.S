    .file   "mm2.S"
    .text
    .globl  mm2
    .type   mm2, @function
    .p2align 4

mm2:
    # Prologue
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp          # keep stack aligned

    # Dimensions: rdi=ni, rsi=nj, rdx=nk, rcx=nl
    # Save to callee-saved
    mov     %rdi, %r12         # r12 = ni
    mov     %rsi, %r13         # r13 = nj
    mov     %rdx, %r14         # r14 = nk
    mov     %rcx, %r15         # r15 = nl

    # Pointers from stack:
    # At entry: [rsp+8]=tmp, [rsp+16]=A, [rsp+24]=B, [rsp+32]=C, [rsp+40]=D
    # After 5 pushes (40 bytes) + sub 16 = 56 bytes offset
    # So original [rsp+8] is at [rsp + 56 + 8] = [rsp+64]
    mov     64(%rsp), %rbx     # rbx = tmp
    mov     72(%rsp), %r8      # r8  = A
    mov     80(%rsp), %r9      # r9  = B
    mov     88(%rsp), %r10     # r10 = C
    mov     96(%rsp), %r11     # r11 = D

    # Save alpha (xmm0) and beta (xmm1)
    movapd  %xmm0, %xmm10      # xmm10 = alpha
    movapd  %xmm1, %xmm11      # xmm11 = beta

    # Precompute row strides (in bytes)
    # tmp row stride = nj * 8
    mov     %r13, %rax
    sal     $3, %rax
    mov     %rax, %r13         # r13 = nj*8  (but we need nj later too!)

    # Hmm, I need to keep the original dimensions. Let me not overwrite them.
    # Let me use temporary computations.

    # Actually, let me just compute strides on the fly or use separate registers.
    # I have: r12=ni, r13=nj, r14=nk, r15=nl
    # Strides:
    #   tmp: nj*8
    #   A:   nk*8
    #   B:   nj*8
    #   C:   nl*8
    #   D:   nl*8

    # I'll compute them when needed.

    # ============================================================
    # Step 1: tmp = A * B
    # ============================================================
    # Zero tmp
    xor     %rcx, %rcx         # i = 0
.Lzero_i:
    cmp     %r12, %rcx
    jae     .Lzero_done
    # Zero row rcx of tmp: rbx + rcx * (nj*8), for nj doubles
    mov     %r13, %rax         # rax = nj
    imul    %rax, %rax, %rax   # rax = nj*nj? No.
    # I need rcx * nj * 8
    mov     %r13, %rax
    sal     $3, %rax           # rax = nj*8
    imul    %rcx, %rax         # rax = i * nj * 8
    lea     (%rbx,%rax), %rsi  # rsi = &tmp[i][0]
    xor     %rdx, %rdx         # j = 0
    xorps   %xmm0, %xmm0
    movdqa  %xmm0, %ymm0
.Lzero_j:
    cmp     %r13, %rdx         # j >= nj?
    jae     .Lzero_next_i
    # Vector part: while at least 8 remaining
    mov     %r13, %rax
    sub     %rdx, %rax
    cmp     $8, %rax
    jl      .Lzero_tail
    movdqa  %ymm0, (%rsi,%rdx,8)
    add     $8, %rdx
    jmp     .Lzero_j
.Lzero_tail:
    mov     %r13, %rax
    sub     %rdx, %rax
    jz      .Lzero_next_i
    movsd   %xmm0, (%rsi,%rdx,8)
    inc     %rdx
    jmp     .Lzero_tail
.Lzero_next_i:
    inc     %rcx
    jmp     .Lzero_i
.Lzero_done:

    # Compute tmp = A * B
    # for i = 0..ni-1:
    #   for k = 0..nk-1:
    #     a = A[i][k]
    #     for j = 0..nj-1: tmp[i][j] += a * B[k][j]

    xor     %rcx, %rcx         # i = 0
.Ls1_i:
    cmp     %r12, %rcx         # i >= ni?
    jae     .Ls1_done
    # Base pointers for this i
    mov     %r14, %rax         # rax = nk
    sal     $3, %rax           # rax = nk*8
    imul    %rcx, %rax         # rax = i * nk * 8
    lea     (%r8,%rax), %rsi   # rsi = &A[i][0]

    mov     %r13, %rax         # rax = nj
    sal     $3, %rax           # rax = nj*8
    imul    %rcx, %rax         # rax = i * nj * 8
    lea     (%rbx,%rax), %r9   # r9 = &tmp[i][0]  (overwrite r9, was B pointer)

    # I need B pointer. Let me reload or use a different reg.
    # I used r9 for B. Let me save B in rbx? No, rbx is tmp.
    # Let me reload B from stack.
    # Actually, I stored B in r9 initially. Let me use a different approach.

    # Let me use rbp for B pointer.
    mov     80(%rsp), %rbp     # rbp = B

    xor     %rdx, %rdx         # k = 0
.Ls1_k:
    cmp     %r14, %rdx         # k >= nk?
    jae     .Ls1_next_i
    # a = A[i][k] = rsi + k*8
    movsd   (%rsi,%rdx,8), %xmm0  # xmm0 = a

    # Broadcast a to ymm
    vbroadcastsd %xmm0, %ymm0

    # B[k][j] = rbp + k*(nj*8) + j*8
    mov     %r13, %rax         # rax = nj
    sal     $3, %rax           # rax = nj*8
    imul    %rdx, %rax         # rax = k * nj * 8
    lea     (%rbp,%rax), %rsi  # rsi = &B[k][0]

    xor     %r8, %r8           # j = 0
.Ls1_j:
    cmp     %r13, %r8          # j >= nj?
    jae     .Ls1_next_k
    # Vector part
    mov     %r13, %rax
    sub     %r8, %rax
    cmp     $8, %rax
    jl      .Ls1_j_tail
    vmovupd %ymm1, (%rsi,%r8,8)   # ymm1 = B[k][j..j+7]
    vmulupd %ymm1, %ymm1, %ymm0    # ymm1 *= a
    vmovupd %ymm2, (%r9,%r8,8)    # ymm2 = tmp[i][j..j+7]
    vaddupd %ymm2, %ymm2, %ymm1    # ymm2 += ymm1
    vmovupd (%r9,%r8,8), %ymm2     # store back
    add     $8, %r8
    jmp     .Ls1_j
.Ls1_j_tail:
    mov     %r13, %rax
    sub     %r8, %rax
    jz      .Ls1_next_k
    movsd   (%rsi,%r8,8), %xmm1   # xmm1 = B[k][j]
    mulsd   %xmm1, %xmm0           # xmm1 = a * B[k][j]
    movsd   (%r9,%r8,8), %xmm2    # xmm2 = tmp[i][j]
    addsd   %xmm2, %xmm1           # xmm1 += tmp[i][j]
    movsd   %xmm1, (%r9,%r8,8)    # store back
    inc     %r8
    jmp     .Ls1_j_tail
.Ls1_next_k:
    inc     %rdx
    jmp     .Ls1_k
.Ls1_next_i:
    inc     %rcx
    jmp     .Ls1_i
.Ls1_done:

    # ============================================================
    # Step 2: D = beta * D + alpha * (tmp * C)
    # ============================================================
    # First, scale D by beta
    xor     %rcx, %rcx         # i = 0
.Ls2_scale_i:
    cmp     %r12, %rcx         # i >= ni?
    jae     .Ls2_scale_done
    # D row i: r11 + i * (nl*8)
    mov     %r15, %rax         # rax = nl
    sal     $3, %rax           # rax = nl*8
    imul    %rcx, %rax         # rax = i * nl * 8
    lea     (%r11,%rax), %rsi  # rsi = &D[i][0]
    xor     %rdx, %rdx         # l = 0
.Ls2_scale_l:
    cmp     %r15, %rdx         # l >= nl?
    jae     .Ls2_scale_next_i
    mov     %r15, %rax
    sub     %rdx, %rax
    cmp     $8, %rax
    jl      .Ls2_scale_tail
    vmovupd %ymm0, (%rsi,%rdx,8)
    vmulupd %ymm0, %ymm0, %ymm11  # *= beta
    vmovupd (%rsi,%rdx,8), %ymm0
    add     $8, %rdx
    jmp     .Ls2_scale_l
.Ls2_scale_tail:
    mov     %r15, %rax
    sub     %rdx, %rax
    jz      .Ls2_scale_next_i
    movsd   (%rsi,%rdx,8), %xmm0
    mulsd   %xmm0, %xmm11        # *= beta
    movsd   %xmm0, (%rsi,%rdx,8)
    inc     %rdx
    jmp     .Ls2_scale_tail
.Ls2_scale_next_i:
    inc     %rcx
    jmp     .Ls2_scale_i
.Ls2_scale_done:

    # Now D += alpha * (tmp * C)
    # for i = 0..ni-1:
    #   for j = 0..nj-1:
    #     a = tmp[i][j]
    #     scale = alpha * a
    #     for l = 0..nl-1: D[i][l] += scale * C[j][l]

    xor     %rcx, %rcx         # i = 0
.Ls2_i:
    cmp     %r12, %rcx         # i >= ni?
    jae     .Ls2_done
    # tmp row i: rbx + i * (nj*8)
    mov     %r13, %rax         # rax = nj
    sal     $3, %rax           # rax = nj*8
    imul    %rcx, %rax         # rax = i * nj * 8
    lea     (%rbx,%rax), %rsi  # rsi = &tmp[i][0]

    # D row i: r11 + i * (nl*8)
    mov     %r15, %rax         # rax = nl
    sal     $3, %rax           # rax = nl*8
    imul    %rcx, %rax         # rax = i * nl * 8
    lea     (%r11,%rax), %r9   # r9 = &D[i][0]

    xor     %rdx, %rdx         # j = 0
.Ls2_j:
    cmp     %r13, %rdx         # j >= nj?
    jae     .Ls2_next_i
    # a = tmp[i][j]
    movsd   (%rsi,%rdx,8), %xmm0  # xmm0 = a
    mulsd   %xmm0, %xmm10           # xmm0 = alpha * a = scale

    # Broadcast scale
    vbroadcastsd %xmm0, %ymm0

    # C row j: r10 + j * (nl*8)
    mov     %r15, %rax         # rax = nl
    sal     $3, %rax           # rax = nl*8
    imul    %rdx, %rax         # rax = j * nl * 8
    lea     (%r10,%rax), %rsi  # rsi = &C[j][0]

    xor     %r8, %r8           # l = 0
.Ls2_l:
    cmp     %r15, %r8          # l >= nl?
    jae     .Ls2_next_j
    mov     %r15, %rax
    sub     %r8, %rax
    cmp     $8, %rax
    jl      .Ls2_l_tail
    vmovupd %ymm1, (%rsi,%r8,8)   # ymm1 = C[j][l..l+7]
    vmulupd %ymm1, %ymm1, %ymm0    # ymm1 *= scale
    vmovupd %ymm2, (%r9,%r8,8)    # ymm2 = D[i][l..l+7]
    vaddupd %ymm2, %ymm2, %ymm1    # ymm2 += ymm1
    vmovupd (%r9,%r8,8), %ymm2     # store back
    add     $8, %r8
    jmp     .Ls2_l
.Ls2_l_tail:
    mov     %r15, %rax
    sub     %r8, %rax
    jz      .Ls2_next_j
    movsd   (%rsi,%r8,8), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   (%r9,%r8,8), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r9,%r8,8)
    inc     %r8
    jmp     .Ls2_l_tail
.Ls2_next_j:
    inc     %rdx
    jmp     .Ls2_j
.Ls2_next_i:
    inc     %rcx
    jmp     .Ls2_i
.Ls2_done:

    # Epilogue
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .section .note.GNU-stack,"",@progbits
