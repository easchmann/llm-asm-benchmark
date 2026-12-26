.text
.globl gemver
.type gemver, @function
gemver:
    push    %rbx                # save callee-saved registers
    push    %r12

    vmovapd %xmm0, %xmm5        # alpha -> xmm5 (persistent)
    vmovapd %xmm1, %xmm6        # beta  -> xmm6 (persistent)

    mov     %rdi, %rbx          # rbx = n (persistent)
    # rsi = base_A (persistent)
    # rdx = u1_base, rcx = v1_base, r8 = u2_base, r9 = v2_base (phase 1 only)

    ################################################################
    # Phase 1: A += u1*v1^T + u2*v2^T
    ################################################################
    mov     %rsi, %rdi          # row_ptr = base_A
    xor     %rax, %rax          # i = 0

.Lphase1_outer:
    # broadcast u1[i] and u2[i]
    vmovsd  (%rdx,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmovsd  (%r8,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # vectorized inner loop (step 4)
    xor     %r12, %r12          # j = 0
    mov     %rbx, %r10
    shr     $2, %r10            # r10 = n/4
    test    %r10, %r10
    jz      .Lphase1_scalar

.Lphase1_vector:
    vmovupd (%rcx,%r12,8), %ymm2        # v1[j:j+4]
    vmovupd (%r9,%r12,8), %ymm3         # v2[j:j+4]
    vmulpd  %ymm2, %ymm0, %ymm4         # u1_i * v1
    vfmadd231pd %ymm3, %ymm1, %ymm4     # += u2_i * v2
    vmovupd (%rdi,%r12,8), %ymm7        # A row (use ymm7 to preserve alpha in ymm5)
    vaddpd  %ymm4, %ymm7, %ymm7
    vmovupd %ymm7, (%rdi,%r12,8)        # store back
    add     $4, %r12
    dec     %r10
    jnz     .Lphase1_vector

.Lphase1_scalar:
    cmp     %rbx, %r12
    jge     .Lphase1_next_row
.Lphase1_scalar_loop:
    movsd   (%rcx,%r12,8), %xmm2        # v1[j]
    movsd   (%r9,%r12,8), %xmm3         # v2[j]
    mulsd   %xmm0, %xmm2                # u1_i * v1[j]
    mulsd   %xmm1, %xmm3                # u2_i * v2[j]
    addsd   %xmm3, %xmm2
    movsd   (%rdi,%r12,8), %xmm3        # A[i*n+j]
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdi,%r12,8)
    inc     %r12
    cmp     %rbx, %r12
    jl      .Lphase1_scalar_loop

.Lphase1_next_row:
    lea     (%rdi,%rbx,8), %rdi         # row_ptr += n*8
    inc     %rax
    cmp     %rbx, %rax
    jl      .Lphase1_outer

    ################################################################
    # Phase 2: x += beta * A^T * y + z
    ################################################################
    # Load pointers from stack (after saved rbx, r12, return address)
    mov     24(%rsp), %r10              # w (save for phase 3)
    mov     32(%rsp), %r11              # x
    mov     40(%rsp), %r12              # y
    mov     48(%rsp), %r8               # z

    # --- Step 2a: x += z (vectorized) ---
    mov     %r11, %rdx                  # x_ptr
    mov     %r8, %r9                    # z_ptr
    mov     %rbx, %rcx
    shr     $2, %rcx                    # rcx = n/4
    test    %rcx, %rcx
    jz      .Lphase2a_scalar
.Lphase2a_vector:
    vmovupd (%r9), %ymm0
    vmovupd (%rdx), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)
    add     $32, %r9
    add     $32, %rdx
    dec     %rcx
    jnz     .Lphase2a_vector
.Lphase2a_scalar:
    mov     %rbx, %rcx
    and     $3, %rcx                    # remainder count
    test    %rcx, %rcx
    jz      .Lphase2b                   # jump to phase 2b label
.Lphase2a_scalar_loop:
    movsd   (%r9), %xmm0
    addsd   (%rdx), %xmm0
    movsd   %xmm0, (%rdx)
    add     $8, %r9
    add     $8, %rdx
    dec     %rcx
    jnz     .Lphase2a_scalar_loop

.Lphase2b:                              # label for phase 2b entry
    # --- Step 2b: x += beta * A^T * y ---
    mov     %rsi, %rdi                  # row_ptr = base_A
    xor     %rax, %rax                  # j = 0

.Lphase2b_outer:
    # load y[j], compute beta*y[j], broadcast
    vmovsd  (%r12,%rax,8), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0         # beta * y[j]
    vbroadcastsd %xmm0, %ymm1

    # initialize pointers for inner loop (used by both vector and scalar)
    mov     %rdi, %r8                   # A_row_ptr
    mov     %r11, %r9                   # x_ptr

    # vectorized inner loop over columns (i step 4)
    mov     %rbx, %rcx
    shr     $2, %rcx                    # rcx = n/4
    test    %rcx, %rcx
    jz      .Lphase2b_scalar
.Lphase2b_vector:
    vmovupd (%r8), %ymm0                # A[j][i:i+4]
    vmovupd (%r9), %ymm2                # x[i:i+4]
    vfmadd231pd %ymm0, %ymm1, %ymm2     # x += beta*y_j * A_row
    vmovupd %ymm2, (%r9)
    add     $32, %r8
    add     $32, %r9
    dec     %rcx
    jnz     .Lphase2b_vector

.Lphase2b_scalar:
    mov     %rbx, %rcx
    and     $3, %rcx                    # remainder count
    test    %rcx, %rcx
    jz      .Lphase2b_next_row
.Lphase2b_scalar_loop:
    movsd   (%r8), %xmm0                # A[j][i]
    mulsd   %xmm1, %xmm0                # * beta*y_j (xmm1 = low 64 of ymm1)
    addsd   (%r9), %xmm0                # + x[i]
    movsd   %xmm0, (%r9)
    add     $8, %r8
    add     $8, %r9
    dec     %rcx
    jnz     .Lphase2b_scalar_loop

.Lphase2b_next_row:
    lea     (%rdi,%rbx,8), %rdi         # next row
    inc     %rax
    cmp     %rbx, %rax
    jl      .Lphase2b_outer

    ################################################################
    # Phase 3: w += alpha * A * x
    ################################################################
    mov     %rsi, %rdi                  # row_ptr = base_A
    xor     %rax, %rax                  # i = 0

.Lphase3_outer:
    vxorpd  %ymm2, %ymm2, %ymm2         # vector accumulator
    vxorpd  %xmm3, %xmm3, %xmm3         # scalar accumulator

    # initialize pointers for inner loop (used by both vector and scalar)
    mov     %rdi, %r8                   # A_row_ptr
    mov     %r11, %r9                   # x_ptr

    # vectorized inner loop (step 4)
    mov     %rbx, %rcx
    shr     $2, %rcx                    # rcx = n/4
    test    %rcx, %rcx
    jz      .Lphase3_scalar
.Lphase3_vector:
    vmovupd (%r8), %ymm0                # A[i][j:j+4]
    vmovupd (%r9), %ymm1                # x[j:j+4]
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    add     $32, %r8
    add     $32, %r9
    dec     %rcx
    jnz     .Lphase3_vector

.Lphase3_scalar:
    mov     %rbx, %rcx
    and     $3, %rcx                    # remainder count
    test    %rcx, %rcx
    jz      .Lphase3_hsum
.Lphase3_scalar_loop:
    movsd   (%r8), %xmm0                # A[i][j]
    mulsd   (%r9), %xmm0                # * x[j]
    addsd   %xmm0, %xmm3                # accumulate scalar
    add     $8, %r8
    add     $8, %r9
    dec     %rcx
    jnz     .Lphase3_scalar_loop

.Lphase3_hsum:
    # horizontal sum of ymm2
    vextractf128 $1, %ymm2, %xmm4       # high 128 bits
    vaddpd  %xmm4, %xmm2, %xmm2         # low + high
    vhaddpd %xmm2, %xmm2, %xmm2         # sum of two doubles
    addsd   %xmm3, %xmm2                # add scalar remainder

    # multiply by alpha, add to w[i]
    vmulsd  %xmm5, %xmm2, %xmm2
    addsd   (%r10,%rax,8), %xmm2
    movsd   %xmm2, (%r10,%rax,8)

    # next row
    lea     (%rdi,%rbx,8), %rdi
    inc     %rax
    cmp     %rbx, %rax
    jl      .Lphase3_outer

    ################################################################
    # Epilogue
    ################################################################
    vzeroupper
    pop     %r12
    pop     %rbx
    ret

.size gemver, .-gemver
