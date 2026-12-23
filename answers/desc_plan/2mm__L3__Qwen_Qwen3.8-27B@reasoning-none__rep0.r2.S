    .file   "mm2.S"
    .text
    .globl  mm2
    .type   mm2, @function
    .p2align 4

mm2:
    # Prologue
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Stack offsets for pointers:
    # At entry: [rsp+8]=tmp, [rsp+16]=A, [rsp+24]=B, [rsp+32]=C, [rsp+40]=D
    # After 5 pushes (40 bytes): offsets are +40
    mov     48(%rsp), %rbx     # rbx = tmp
    mov     56(%rsp), %r12     # r12 = A
    mov     64(%rsp), %r13     # r13 = B
    mov     72(%rsp), %r14     # r14 = C
    mov     80(%rsp), %r15     # r15 = D

    # Dimensions
    mov     %rdi, %rcx         # rcx = ni
    mov     %rsi, %rdx         # rdx = nj
    mov     %rdi, %r8          # r8  = nk (will be set properly)
    mov     %rdx, %r8          # r8  = nk
    mov     %rcx, %r9          # r9  = nl (will be set properly)
    mov     %r9, %r10          # r10 = nl (temp)

    # Actually, let me redo this carefully
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    mov     %rdi, %r8          # r8 = ni
    mov     %rsi, %r9          # r9 = nj
    mov     %rdx, %r10         # r10 = nk
    mov     %rcx, %r11         # r11 = nl

    # Save alpha and beta
    movapd  %xmm0, %xmm12      # xmm12 = alpha
    movapd  %xmm1, %xmm13      # xmm13 = beta

    # ============================================================
    # Step 1: tmp = A * B
    # Zero tmp first
    # ============================================================
    xor     %rcx, %rcx         # i = 0
.Lzero_i:
    cmp     %r8, %rcx
    jae     .Lzero_done
    # tmp row i: rbx + i * (nj*8)
    mov     %r9, %rax
    sal     $3, %rax
    imul    %rcx, %rax
    lea     (%rbx,%rax), %rsi  # rsi = &tmp[i][0]
    xor     %rdx, %rdx         # j = 0
.Lzero_j:
    cmp     %r9, %rdx
    jae     .Lzero_next_i
    # Vector zero 8
    mov     %r9, %rax
    sub     %rdx, %rax
    cmp     $8, %rax
    jl      .Lzero_tail
    vmovapd %ymm0, (%rsi,%rdx,8)
    add     $8, %rdx
    jmp     .Lzero_j
.Lzero_tail:
    mov     %r9, %rax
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
    cmp     %r8, %rcx
    jae     .Ls1_done
    # A row i: r12 + i * (nk*8)
    mov     %r10, %rax
    sal     $3, %rax
    imul    %rcx, %rax
    lea     (%r12,%rax), %rsi  # rsi = &A[i][0]

    # tmp row i: rbx + i * (nj*8)
    mov     %r9, %rax
    sal     $3, %rax
    imul    %rcx, %rax
    lea     (%rbx,%rax), %r11  # r11 = &tmp[i][0] (temp, will be reused)

    xor     %rdx, %rdx         # k = 0
.Ls1_k:
    cmp     %r10, %rdx
    jae     .Ls1_next_i
    # a = A[i][k]
    movsd   (%rsi,%rdx,8), %xmm0

    # Broadcast a
    vbroadcastsd %xmm0, %ymm0

    # B row k: r13 + k * (nj*8)
    mov     %r9, %rax
    sal     $3, %rax
    imul    %rdx, %rax
    lea     (%r13,%rax), %r10  # r10 = &B[k][0] (temp)

    xor     %r8, %r8           # j = 0
.Ls1_j:
    cmp     %r9, %r8
    jae     .Ls1_next_k
    # Vector part
    mov     %r9, %rax
    sub     %r8, %rax
    cmp     $8, %rax
    jl      .Ls1_j_tail
    vmovupd %ymm1, (%r10,%r8,8)
    vmulpd  %ymm1, %ymm1, %ymm0
    vmovupd %ymm2, (%r11,%r8,8)
    vaddpd  %ymm2, %ymm2, %ymm1
    vmovupd (%r11,%r8,8), %ymm2
    add     $8, %r8
    jmp     .Ls1_j
.Ls1_j_tail:
    mov     %r9, %rax
    sub     %r8, %rax
    jz      .Ls1_next_k
    movsd   (%r10,%r8,8), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   (%r11,%r8,8), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r11,%r8,8)
    inc     %r8
    jmp     .Ls1_j_tail
.Ls1_next_k:
    inc     %rdx
    jmp     .Ls1_k
.Ls1_next_i:
    inc     %rcx
    jmp     .Ls1_i
.Ls1_done:

    # Reload pointer that was clobbered
    mov     64(%rsp), %r13     # r13 = B (restore, was clobbered)
    mov     72(%rsp), %r14     # r14 = C (restore, was clobbered)

    # ============================================================
    # Step 2: D = beta * D + alpha * (tmp * C)
    # ============================================================
    # Scale D by beta
    xor     %rcx, %rcx         # i = 0
.Ls2_scale_i:
    cmp     %r8, %rcx
    jae     .Ls2_scale_done
    # D row i: r15 + i * (nl*8)
    mov     %r11, %rax         # r11 = nl
    sal     $3, %rax
    imul    %rcx, %rax
    lea     (%r15,%rax), %rsi  # rsi = &D[i][0]
    xor     %rdx, %rdx         # l = 0
.Ls2_scale_l:
    cmp     %r11, %rdx
    jae     .Ls2_scale_next_i
    mov     %r11, %rax
    sub     %rdx, %rax
    cmp     $8, %rax
    jl      .Ls2_scale_tail
    vmovupd %ymm0, (%rsi,%rdx,8)
    vmulpd  %ymm0, %ymm0, %ymm13
    vmovupd (%rsi,%rdx,8), %ymm0
    add     $8, %rdx
    jmp     .Ls2_scale_l
.Ls2_scale_tail:
    mov     %r11, %rax
    sub     %rdx, %rax
    jz      .Ls2_scale_next_i
    movsd   (%rsi,%rdx,8), %xmm0
    mulsd   %xmm0, %xmm13
    movsd   %xmm0, (%rsi,%rdx,8)
    inc     %rdx
    jmp     .Ls2_scale_tail
.Ls2_scale_next_i:
    inc     %rcx
    jmp     .Ls2_scale_i
.Ls2_scale_done:

    # D += alpha * (tmp * C)
    # for i = 0..ni-1:
    #   for j = 0..nj-1:
    #     a = tmp[i][j]
    #     scale = alpha * a
    #     for l = 0..nl-1: D[i][l] += scale * C[j][l]

    xor     %rcx, %rcx         # i = 0
.Ls2_i:
    cmp     %r8, %rcx
    jae     .Ls2_done
    # tmp row i: rbx + i * (nj*8)
    mov     %r9, %rax
    sal     $3, %rax
    imul    %rcx, %rax
    lea     (%rbx,%rax), %rsi  # rsi = &tmp[i][0]

    # D row i: r15 + i * (nl*8)
    mov     %r11, %rax
    sal     $3, %rax
    imul    %rcx, %rax
    lea     (%r15,%rax), %r12  # r12 = &D[i][0] (temp)

    xor     %rdx, %rdx         # j = 0
.Ls2_j:
    cmp     %r9, %rdx
    jae     .Ls2_next_i
    # a = tmp[i][j]
    movsd   (%rsi,%rdx,8), %xmm0
    mulsd   %xmm0, %xmm12      # xmm0 = alpha * a

    # Broadcast scale
    vbroadcastsd %xmm0, %ymm0

    # C row j: r14 + j * (nl*8)
    mov     %r11, %rax
    sal     $3, %rax
    imul    %rdx, %rax
    lea     (%r14,%rax), %rsi  # rsi = &C[j][0] (temp)

    xor     %r8, %r8           # l = 0
.Ls2_l:
    cmp     %r11, %r8
    jae     .Ls2_next_j
    mov     %r11, %rax
    sub     %r8, %rax
    cmp     $8, %rax
    jl      .Ls2_l_tail
    vmovupd %ymm1, (%rsi,%r8,8)
    vmulpd  %ymm1, %ymm1, %ymm0
    vmovupd %ymm2, (%r12,%r8,8)
    vaddpd  %ymm2, %ymm2, %ymm1
    vmovupd (%r12,%r8,8), %ymm2
    add     $8, %r8
    jmp     .Ls2_l
.Ls2_l_tail:
    mov     %r11, %rax
    sub     %r8, %rax
    jz      .Ls2_next_j
    movsd   (%rsi,%r8,8), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   (%r12,%r8,8), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r12,%r8,8)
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
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .section .note.GNU-stack,"",@progbits
