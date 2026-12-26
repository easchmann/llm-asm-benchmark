.section .text
.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers and set up frame pointer
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp            # align stack to 16 bytes; this slot will hold E

    # Save register arguments into callee-saved registers
    mov     %rdi, %rbx          # ni
    mov     %rsi, %r12          # nj
    mov     %rdx, %r13          # nk
    mov     %rcx, %r14          # nl
    mov     %r8,  %r15          # nm
    mov     %r9,  (%rsp)        # save E (6th argument)

    # Stack arguments (relative to %rbp after push %rbp and 5 pushes):
    # A = 16(%rbp), B = 24(%rbp), F = 32(%rbp)
    # C = 40(%rbp), D = 48(%rbp), G = 56(%rbp)

    # ------------------------------------------------------------
    # First multiplication: E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # ------------------------------------------------------------

    # Zero E (ni rows, nj columns)
    mov     (%rsp), %r8         # E base
    mov     %rbx, %rsi          # ni
    mov     %r12, %rdx          # nj
    mov     %r12, %rcx
    shl     $3, %rcx            # nj * 8 (row stride in bytes)
    vxorpd  %ymm0, %ymm0, %ymm0
    test    %rsi, %rsi
    jz      .L1_after_zero_E
    xor     %rax, %rax          # row index i
.L1_zero_E_i_loop:
    mov     %r8, %r9            # row start
    mov     %r12, %rdx          # nj
    xor     %r10, %r10          # column index j
    shr     $2, %rdx            # nj/4
    test    %rdx, %rdx
    jz      .L1_zero_E_remainder
.L1_zero_E_vec_loop:
    vmovupd %ymm0, (%r9,%r10,8)
    add     $4, %r10
    dec     %rdx
    jnz     .L1_zero_E_vec_loop
.L1_zero_E_remainder:
    mov     %r12, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    jz      .L1_zero_E_next_row
    lea     (%r9,%r10,8), %r11
.L1_zero_E_scalar_loop:
    vmovsd  %xmm0, (%r11)
    add     $8, %r11
    dec     %rdx
    jnz     .L1_zero_E_scalar_loop
.L1_zero_E_next_row:
    add     %rcx, %r8           # next row: E + nj*8
    inc     %rax
    cmp     %rax, %rsi
    jl      .L1_zero_E_i_loop
.L1_after_zero_E:

    # Load base pointers
    mov     16(%rbp), %r10      # A
    mov     24(%rbp), %r11      # B
    mov     (%rsp), %r8         # E

    xor     %r9, %r9            # k = 0
.L1_k_loop:
    xor     %rax, %rax          # i = 0
.L1_i_loop:
    # Load A[i][k] and broadcast
    mov     %rax, %rdx
    imul    %r13, %rdx          # i * nk
    add     %r9, %rdx           # + k
    movsd   (%r10,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # B row for this k, E row for this i
    mov     %r9, %rdx
    imul    %r12, %rdx          # k * nj
    lea     (%r11,%rdx,8), %rsi     # B_row
    mov     %rax, %rdx
    imul    %r12, %rdx          # i * nj
    lea     (%r8,%rdx,8), %rdi        # E_row

    xor     %rcx, %rcx          # j = 0
    mov     %r12, %rdx
    shr     $2, %rdx            # nj/4
    test    %rdx, %rdx
    jz      .L1_remainder_loop
.L1_vec_loop:
    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd (%rdi,%rcx,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rcx,8)
    add     $4, %rcx
    dec     %rdx
    jnz     .L1_vec_loop

.L1_remainder_loop:
    mov     %r12, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    jz      .L1_next_i
    # %rcx already holds the starting column for remainder
.L1_scalar_loop:
    movsd   (%rsi,%rcx,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%rdi,%rcx,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdi,%rcx,8)
    inc     %rcx
    dec     %rdx
    jnz     .L1_scalar_loop

.L1_next_i:
    inc     %rax
    cmp     %rax, %rbx
    jl      .L1_i_loop

    inc     %r9
    cmp     %r9, %r13
    jl      .L1_k_loop

    # ------------------------------------------------------------
    # Second multiplication: F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    # ------------------------------------------------------------

    # Zero F (nj rows, nl columns)
    mov     32(%rbp), %rdi      # F base
    mov     %r12, %rsi          # nj
    mov     %r14, %rdx          # nl
    mov     %r14, %rcx
    shl     $3, %rcx            # nl * 8 (row stride in bytes)
    vxorpd  %ymm0, %ymm0, %ymm0
    test    %rsi, %rsi
    jz      .L2_after_zero_F
    xor     %rax, %rax
.L2_zero_F_i_loop:
    mov     %rdi, %r9
    mov     %r14, %rdx          # nl
    xor     %r10, %r10
    shr     $2, %rdx
    test    %rdx, %rdx
    jz      .L2_zero_F_remainder
.L2_zero_F_vec_loop:
    vmovupd %ymm0, (%r9,%r10,8)
    add     $4, %r10
    dec     %rdx
    jnz     .L2_zero_F_vec_loop
.L2_zero_F_remainder:
    mov     %r14, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    jz      .L2_zero_F_next_row
    lea     (%r9,%r10,8), %r11
.L2_zero_F_scalar_loop:
    vmovsd  %xmm0, (%r11)
    add     $8, %r11
    dec     %rdx
    jnz     .L2_zero_F_scalar_loop
.L2_zero_F_next_row:
    add     %rcx, %rdi          # next row: F + nl*8
    inc     %rax
    cmp     %rax, %rsi
    jl      .L2_zero_F_i_loop
.L2_after_zero_F:

    # Load base pointers
    mov     40(%rbp), %r10      # C
    mov     48(%rbp), %r11      # D
    mov     32(%rbp), %r8       # F

    xor     %r9, %r9            # m = 0
.L2_m_loop:
    xor     %rax, %rax          # j = 0
.L2_j_loop:
    # Load C[j][m] and broadcast
    mov     %rax, %rdx
    imul    %r15, %rdx          # j * nm
    add     %r9, %rdx           # + m
    movsd   (%r10,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # D row for this m, F row for this j
    mov     %r9, %rdx
    imul    %r14, %rdx          # m * nl
    lea     (%r11,%rdx,8), %rsi     # D_row
    mov     %rax, %rdx
    imul    %r14, %rdx          # j * nl
    lea     (%r8,%rdx,8), %rdi        # F_row

    xor     %rcx, %rcx          # l = 0
    mov     %r14, %rdx
    shr     $2, %rdx            # nl/4
    test    %rdx, %rdx
    jz      .L2_remainder_loop
.L2_vec_loop:
    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd (%rdi,%rcx,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rcx,8)
    add     $4, %rcx
    dec     %rdx
    jnz     .L2_vec_loop

.L2_remainder_loop:
    mov     %r14, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    jz      .L2_next_j
    # %rcx holds starting column
.L2_scalar_loop:
    movsd   (%rsi,%rcx,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%rdi,%rcx,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdi,%rcx,8)
    inc     %rcx
    dec     %rdx
    jnz     .L2_scalar_loop

.L2_next_j:
    inc     %rax
    cmp     %rax, %r12
    jl      .L2_j_loop

    inc     %r9
    cmp     %r9, %r15
    jl      .L2_m_loop

    # ------------------------------------------------------------
    # Third multiplication: G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    # ------------------------------------------------------------

    # Zero G (ni rows, nl columns)
    mov     56(%rbp), %rdi      # G base
    mov     %rbx, %rsi          # ni
    mov     %r14, %rdx          # nl
    mov     %r14, %rcx
    shl     $3, %rcx            # nl * 8 (row stride in bytes)
    vxorpd  %ymm0, %ymm0, %ymm0
    test    %rsi, %rsi
    jz      .L3_after_zero_G
    xor     %rax, %rax
.L3_zero_G_i_loop:
    mov     %rdi, %r9
    mov     %r14, %rdx          # nl
    xor     %r10, %r10
    shr     $2, %rdx
    test    %rdx, %rdx
    jz      .L3_zero_G_remainder
.L3_zero_G_vec_loop:
    vmovupd %ymm0, (%r9,%r10,8)
    add     $4, %r10
    dec     %rdx
    jnz     .L3_zero_G_vec_loop
.L3_zero_G_remainder:
    mov     %r14, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    jz      .L3_zero_G_next_row
    lea     (%r9,%r10,8), %r11
.L3_zero_G_scalar_loop:
    vmovsd  %xmm0, (%r11)
    add     $8, %r11
    dec     %rdx
    jnz     .L3_zero_G_scalar_loop
.L3_zero_G_next_row:
    add     %rcx, %rdi          # next row: G + nl*8
    inc     %rax
    cmp     %rax, %rsi
    jl      .L3_zero_G_i_loop
.L3_after_zero_G:

    # Load base pointers (E from stack slot, F and G from stack args)
    mov     (%rsp), %r10        # E
    mov     32(%rbp), %r11      # F
    mov     56(%rbp), %r8       # G

    xor     %r9, %r9            # j = 0
.L3_j_loop:
    xor     %rax, %rax          # i = 0
.L3_i_loop:
    # Load E[i][j] and broadcast
    mov     %rax, %rdx
    imul    %r12, %rdx          # i * nj
    add     %r9, %rdx           # + j
    movsd   (%r10,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # F row for this j, G row for this i
    mov     %r9, %rdx
    imul    %r14, %rdx          # j * nl
    lea     (%r11,%rdx,8), %rsi     # F_row
    mov     %rax, %rdx
    imul    %r14, %rdx          # i * nl
    lea     (%r8,%rdx,8), %rdi        # G_row

    xor     %rcx, %rcx          # l = 0
    mov     %r14, %rdx
    shr     $2, %rdx            # nl/4
    test    %rdx, %rdx
    jz      .L3_remainder_loop
.L3_vec_loop:
    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd (%rdi,%rcx,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rcx,8)
    add     $4, %rcx
    dec     %rdx
    jnz     .L3_vec_loop

.L3_remainder_loop:
    mov     %r14, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    jz      .L3_next_i
    # %rcx holds starting column
.L3_scalar_loop:
    movsd   (%rsi,%rcx,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%rdi,%rcx,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdi,%rcx,8)
    inc     %rcx
    dec     %rdx
    jnz     .L3_scalar_loop

.L3_next_i:
    inc     %rax
    cmp     %rax, %rbx
    jl      .L3_i_loop

    inc     %r9
    cmp     %r9, %r12
    jl      .L3_j_loop

    # Epilogue
    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mm3, .-mm3
