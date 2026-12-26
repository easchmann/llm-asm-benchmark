    .text
    .globl mm3
    .type mm3, @function
mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r14
    push %r15
    sub $8, %rsp
    and $-16, %rsp

    mov %rdi, %r12    # ni
    mov %rsi, %r13    # nj
    mov %rdx, %r14    # nk
    mov %rcx, %r15    # nl
    mov %r8, %rax     # nm (temporarily)
    mov %r9, %rbx     # E
    mov [rbp+8+40], %r10  # G
    mov [rbp+8+24], %r11  # F
    mov [rbp+8+16], %r8   # B
    mov [rbp+8+8], %r9    # A
    mov %rax, %r14         # nk (already in r14? no, r14 was nk, rax was nm)
    # Wait, let me re-check the stack layout and assignments carefully.
    # After push rbx, r12, r13, r14, r15, r14, r15:
    # Actually, let me redo the stack setup more carefully.

# Let me restart with a cleaner approach.

    .text
    .globl mm3
    .type mm3, @function
mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp

    # Save arguments from original registers (before we clobber them)
    mov %rdi, %r12     # r12 = ni
    mov %rsi, %r13     # r13 = nj
    mov %rdx, %r14     # r14 = nk
    mov %rcx, %r15     # r15 = nl
    mov %r8, %rax      # nm
    mov %r9, %rbx      # rbx = E ptr

    # Stack args are at rbp+8, rbp+16, rbp+24, rbp+32, rbp+40, rbp+48
    mov [rbp+8], %r10  # A ptr
    mov [rbp+16], %r11 # B ptr
    mov [rbp+24], %rax # F ptr
    mov [rbp+32], %rcx # C ptr
    mov [rbp+40], %rdx # D ptr
    mov [rbp+48], %rsi # G ptr

    # Store nm in a local
    mov %rax, [rbp-8]  # nm

    # Now set up for E = A * B
    # A is r10, B is r11, E is rbx
    # ni = r12, nj = r13, nk = r14

    # E = A * B: ni x nj = (ni x nk) * (nk x nj)
    xor %r10, %r10  # i = 0
    jmp .Louter1

.Louter1:
    # row_E = E + i * nj * 8
    mov %r12, %rax
    mov %r13, %rdx
    mul %rdx        # rax:rdx = ni * nj
    lea (%rbx,%rdx,8), %r8   # r8 = E + i*nj (pointer, but we need byte offset)
    # Actually: E + i * nj * 8
    mov %r12, %rax
    mov %r13, %rdx
    mul %rdx
    shl %rdx, 3
    add %rbx, %rdx
    # rdx = E + i*nj*8 (byte address)

    # Zero the row: zero rdx[0..nj-1]
    mov %r13, %rax  # rax = nj
    xor %r9, %r9    # j = 0
    # Zero 4 at a time
    xorps %xmm0, %xmm0
    .Lzero1:
    cmp $4, %rax
    jle .Lzero1rem
    movaps %xmm0, (%r9,%rdx)   # store 4 zeros... wait, xmm0 is 128-bit = 2 doubles
    # I need ymm for 4 doubles
    xorps %xmm0, %xmm0
    vzeroupper
    # Let me use vzero and store
    # Actually, let me just use a loop to zero
    jmp .Lzero1b

.Lzero1b:
    cmp $4, %rax
    jle .Lzero1rem
    # Store 4 doubles of zero
    vmovapd .LC0(%rip), %ymm0
    vmovapd %ymm0, (%r9,%rdx)
    add $32, %r9
    add $4, %r9    # r9 += 4 elements
    sub $4, %rax
    vzeroupper
    jmp .Lzero1b

.Lzero1rem:
    # Handle remaining 1-3 elements
    test %rax, %rax
    je .Lkloop1
    movsd .LC0(%rip), %xmm0
    .Lzero1rem2:
    test %rax, %rax
    je .Lkloop1
    movsd %xmm0, (%r9,%rdx)
    add $8, %r9
    dec %rax
    jmp .Lzero1rem2

.Lkloop1:
    # k loop: for k = 0; k < nk; k++
    xor %r9, %r9
    jmp .Lkloop1c

.Lkloop1c:
    cmp %r14, %r9   # k vs nk
    jge .Louter1inc
    # a = A[i][k] = A + i*nk + k
    # A ptr is at [rbp+8]
    mov [rbp+8], %rax   # rax = A ptr
    mov %r12, %rdx      # i
    mov %r14, %rcx      # nk
    mul %rcx            # rax:rdx = i * nk
    add %r9, %rdx       # i*nk + k
    lea (%rax,%rdx,8), %rax  # A[i][k] byte address
    movsd (%rax), %xmm0       # a = A[i][k]
    vbroadcastsd (%rax), %ymm0 # broadcast a to ymm0

    # row_B = B + k * nj * 8
    # B ptr is at [rbp+16]
    mov [rbp+16], %rax   # rax = B ptr
    mov %r9, %rdx         # k
    mov %r13, %rcx        # nj
    mul %rcx              # k * nj
    shl %rdx, 3
    add %rax, %rdx        # B + k*nj*8

    # j loop over nj in blocks of 4
    mov %r13, %rax   # rax = nj (count)
    xor %r11, %r11   # r11 = j (element offset)
    .Ljloop1:
    cmp $4, %rax
    jle .Ljloop1rem
    # Load B[k][j..j+3]
    vmovupd (%r11,%rdx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    # Accumulate into E[i][j..j+3]
    # E row is at rdx saved earlier... wait, I overwrote rdx.
    # Let me restructure. I need to save the E row pointer.

# Let me restart the implementation more carefully.

    .text
    .globl mm3
    .type mm3, @function
mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp

    # Arguments: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Stack: [rbp+8]=A, [rbp+16]=B, [rbp+24]=F, [rbp+32]=C, [rbp+40]=D, [rbp+48]=G
    mov %rdi, %r12    # ni
    mov %rsi, %r13    # nj
    mov %rdx, %r14    # nk
    mov %rcx, %r15    # nl
    mov %r8, %rax     # nm
    mov %r9, %rbx     # E ptr
    mov [rbp+8], %r10   # A
    mov [rbp+16], %r11  # B
    mov [rbp+24], %rax  # F
    mov [rbp+32], %rcx  # C
    mov [rbp+40], %rdx  # D
    mov [rbp+48], %rsi  # G
    mov %rax, [rbp-8]   # nm

    # ============================================================
    # Compute E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
    # ============================================================
    xor %r10, %r10      # i = 0
.Lmm1_outer:
    # Compute E row pointer: E + i * nj * 8
    mov %r12, %rax      # i
    mov %r13, %rdx      # nj
    mul %rdx            # i * nj
    shl %rdx, 3         # * 8
    lea (%rbx,%rdx), %r8   # r8 = E_i (row pointer)

    # Zero out E[i][0..nj-1]
    mov %r13, %rax      # count = nj
    xor %r9, %r9        # offset = 0
    xorps %xmm0, %xmm0
    vzeroupper
    .Lmm1_zero:
    cmp $4, %rax
    jle .Lmm1_zero_rem
    vmovapd .LC0(%rip), %ymm0
    vmovapd %ymm0, (%r8,%r9)
    add $32, %r9
    add $4, %r9         # r9 tracks element count
    sub $4, %rax
    vzeroupper
    jmp .Lmm1_zero
.Lmm1_zero_rem:
    test %rax, %rax
    je .Lmm1_kloop
    movsd .LC0(%rip), %xmm0
.Lmm1_zero_rem2:
    test %rax, %rax
    je .Lmm1_kloop
    movsd %xmm0, (%r8,%r9,8)
    add $1, %r9
    dec %rax
    jmp .Lmm1_zero_rem2

.Lmm1_kloop:
    xor %r9, %r9        # k = 0
.Lmm1_kloop_c:
    cmp %r14, %r9       # k vs nk
    jge .Lmm1_iinc
    # a = A[i][k]
    mov %r10, %rax      # A ptr
    mov %r12, %rdx      # i
    mov %r14, %rcx      # nk
    mul %rcx            # i * nk
    add %r9, %rdx
    lea (%rax,%rdx,8), %rax   # A[i][k]
    vbroadcastsd (%rax), %ymm0

    # B row: B + k * nj * 8
    mov %r11, %rax      # B ptr
    mov %r9, %rdx       # k
    mov %r13, %rcx      # nj
    mul %rcx
    shl %rdx, 3
    add %rax, %rdx      # rdx = B_k row ptr

    # j loop
    mov %r13, %rax      # rax = nj
    xor %r11, %r11      # r11 = j offset (elements)
.Lmm1_jloop:
    cmp $4, %rax
    jle .Lmm1_jloop_rem
    vmovupd (%r11,%rdx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%r11,%r8), %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%r8)
    add $4, %r11
    sub $4, %rax
    vzeroupper
    jmp .Lmm1_jloop
.Lmm1_jloop_rem:
    test %rax, %rax
    je .Lmm1_knext
    # Handle 1-3 remaining elements scalar
    # B[k][j] at B_k + j*8, E[i][j] at E_i + j*8
    # ymm0 has broadcast of a, but we need scalar
    # Reload a as scalar
    # Actually, we can just use the scalar a. Let's reload.
    # Or extract from ymm0: movsd %xmm0, %xmm1 (low double)
    movsd %xmm0, %xmm1   # xmm1 = a
.Lmm1_jloop_rem2:
    test %rax, %rax
    je .Lmm1_knext
    movsd (%r11,%rdx), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r11,%r8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r11,%r8)
    add $1, %r11
    dec %rax
    jmp .Lmm1_jloop_rem2

.Lmm1_knext:
    inc %r9
    jmp .Lmm1_kloop_c

.Lmm1_iinc:
    inc %r10            # i++
    cmp %r12, %r10
    jl .Lmm1_outer

    # ============================================================
    # Compute F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
    # ============================================================
    # C is at [rbp+32], D is at [rbp+40], F is at [rbp+24]
    # nj = r13, nm = [rbp-8], nl = r15
    mov [rbp+24], %rbx  # F ptr -> rbx
    mov [rbp+32], %r10  # C ptr -> r10
    mov [rbp+40], %r11  # D ptr -> r11
    mov [rbp-8], %r12   # nm -> r12 (temporarily overwrite ni, but we saved it? No, r12=ni. Let me use a different reg)
    # I need to be careful. Let me store nm in a local and use a different approach.
    # Actually, let me just reload nm from stack.
    mov [rbp-8], %r12   # r12 = nm (overwrite ni, but we're done with mm1)

    xor %r9, %r9        # i = 0 (row of F, which corresponds to row of C)
.Lmm2_outer:
    # F row: F + i * nl * 8
    mov %r9, %rax       # i
    mov %r15, %rdx      # nl
    mul %rdx
    shl %rdx, 3
    lea (%rbx,%rdx), %r8   # r8 = F_i

    # Zero F[i][0..nl-1]
    mov %r15, %rax
    xor %r9, %r9
    .Lmm2_zero:
    cmp $4, %rax
    jle .Lmm2_zero_rem
    vmovapd .LC0(%rip), %ymm0
    vmovapd %ymm0, (%r8,%r9)
    add $4, %r9
    sub $4, %rax
    vzeroupper
    jmp .Lmm2_zero
.Lmm2_zero_rem:
    test %rax, %rax
    je .Lmm2_kloop
    movsd .LC0(%rip), %xmm0
.Lmm2_zero_rem2:
    test %rax, %rax
    je .Lmm2_kloop
    movsd %xmm0, (%r8,%r9,8)
    add $1, %r9
    dec %rax
    jmp .Lmm2_zero_rem2

.Lmm2_kloop:
    xor %r9, %r9        # k = 0
.Lmm2_kloop_c:
    cmp %r12, %r9       # k vs nm
    jge .Lmm2_iinc
    # c = C[i][k]
    mov %r10, %rax      # C ptr
    mov [rbp-8], %rdx   # nm
    mov %r13, %rcx      # nj (rows of C, but C is nj x nm, so C[i][k] where i is row, k is col)
    # Wait, C is nj x nm. So C[i][k] = C + i*nm + k
    # i is the row index (0..nj-1), k is col (0..nm-1)
    mov %r12, %rcx      # nm
    mul %rcx            # i * nm
    add %r9, %rdx
    lea (%rax,%rdx,8), %rax
    vbroadcastsd (%rax), %ymm0

    # D row: D + k * nl * 8
    mov %r11, %rax      # D ptr
    mov %r9, %rdx       # k
    mov %r15, %rcx      # nl
    mul %rcx
    shl %rdx, 3
    add %rax, %rdx      # D_k row

    # j loop over nl
    mov %r15, %rax
    xor %r11, %r11
.Lmm2_jloop:
    cmp $4, %rax
    jle .Lmm2_jloop_rem
    vmovupd (%r11,%rdx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%r11,%r8), %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%r8)
    add $4, %r11
    sub $4, %rax
    vzeroupper
    jmp .Lmm2_jloop
.Lmm2_jloop_rem:
    test %rax, %rax
    je .Lmm2_knext
    movsd %xmm0, %xmm1
.Lmm2_jloop_rem2:
    test %rax, %rax
    je .Lmm2_knext
    movsd (%r11,%rdx), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r11,%r8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r11,%r8)
    add $1, %r11
    dec %rax
    jmp .Lmm2_jloop_rem2

.Lmm2_knext:
    inc %r9
    jmp .Lmm2_kloop_c

.Lmm2_iinc:
    inc %r13            # Wait, I used r13 for nj. Let me use a different counter.
    # I should use a separate register for i. Let me use r10 for i.
    # This is getting messy. Let me use dedicated loop counters.

# Let me rewrite this more carefully with proper register usage.

    .text
    .globl mm3
    .type mm3, @function
mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp

    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # [rbp+8]=A, [rbp+16]=B, [rbp+24]=F, [rbp+32]=C, [rbp+40]=D, [rbp+48]=G
    mov %rdi, %r12    # ni
    mov %rsi, %r13    # nj
    mov %rdx, %r14    # nk
    mov %rcx, %r15    # nl
    mov %r8, %rax     # nm
    mov %r9, %rbx     # E
    mov [rbp+8], %r10   # A
    mov [rbp+16], %r11  # B
    mov [rbp+24], %rax  # F
    mov [rbp+32], %rcx  # C
    mov [rbp+40], %rdx  # D
    mov [rbp+48], %rsi  # G
    mov %rax, [rbp-8]   # nm

    # E = A * B
    xor %r10, %r10    # i
.Lmm1_i:
    # row_E = E + i*nj*8
    mov %r10, %rax
    mov %r13, %rdx
    mul %rdx
    shl %rdx, 3
    lea (%rbx,%rdx), %r8

    # Zero E row
    mov %r13, %rax
    xor %r9, %r9
.Lmm1_zero:
    cmp $4, %rax
    jle .Lmm1_zero_r
    vmovapd .LC0(%rip), %ymm0
    vmovapd %ymm0, (%r8,%r9)
    add $4, %r9
    sub $4, %rax
    vzeroupper
    jmp .Lmm1_zero
.Lmm1_zero_r:
    test %rax, %rax
    je .Lmm1_k
    movsd .LC0(%rip), %xmm0
.Lmm1_zero_r2:
    test %rax, %rax
    je .Lmm1_k
    movsd %xmm0, (%r8,%r9,8)
    inc %r9
    dec %rax
    jmp .Lmm1_zero_r2

.Lmm1_k:
    xor %r9, %r9      # k
.Lmm1_kc:
    cmp %r14, %r9
    jge .Lmm1_iinc
    # a = A[i][k]
    mov %r10, %rax
    mov %r10, %rdx    # i
    mov %r14, %rcx    # nk
    mul %rcx
    add %r9, %rdx
    lea (%rax,%rdx,8), %rax
    vbroadcastsd (%rax), %ymm0

    # B row = B + k*nj*8
    mov [rbp+16], %rax
    mov %r9, %rdx
    mov %r13, %rcx
    mul %rcx
    shl %rdx, 3
    add %rax, %rdx

    mov %r13, %rax
    xor %r11, %r11
.Lmm1_j:
    cmp $4, %rax
    jle .Lmm1_jr
    vmovupd (%r11,%rdx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%r11,%r8), %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%r8)
    add $4, %r11
    sub $4, %rax
    vzeroupper
    jmp .Lmm1_j
.Lmm1_jr:
    test %rax, %rax
    je .Lmm1_kn
    movsd %xmm0, %xmm1
.Lmm1_jr2:
    test %rax, %rax
    je .Lmm1_kn
    movsd (%r11,%rdx), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r11,%r8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r11,%r8)
    inc %r11
    dec %rax
    jmp .Lmm1_jr2
.Lmm1_kn:
    inc %r9
    jmp .Lmm1_kc
.Lmm1_iinc:
    inc %r10
    cmp %r12, %r10
    jl .Lmm1_i

    # F = C * D
    mov [rbp+24], %rbx   # F
    mov [rbp+32], %r10   # C
    mov [rbp+40], %r11   # D
    mov [rbp-8], %r12    # nm

    xor %r9, %r9        # i (row of F/C)
.Lmm2_i:
    mov %r9, %rax
    mov %r15, %rdx
    mul %rdx
    shl %rdx, 3
    lea (%rbx,%rdx), %r8

    mov %r15, %rax
    xor %r9, %r9
.Lmm2_zero:
    cmp $4, %rax
    jle .Lmm2_zero_r
    vmovapd .LC0(%rip), %ymm0
    vmovapd %ymm0, (%r8,%r9)
    add $4, %r9
    sub $4, %rax
    vzeroupper
    jmp .Lmm2_zero
.Lmm2_zero_r:
    test %rax, %rax
    je .Lmm2_k
    movsd .LC0(%rip), %xmm0
.Lmm2_zero_r2:
    test %rax, %rax
    je .Lmm2_k
    movsd %xmm0, (%r8,%r9,8)
    inc %r9
    dec %rax
    jmp .Lmm2_zero_r2

.Lmm2_k:
    xor %r9, %r9
.Lmm2_kc:
    cmp %r12, %r9
    jge .Lmm2_iinc
    # c = C[i][k], C is nj x nm, so C[i][k] = C + i*nm + k
    mov %r10, %rax
    mov [rbp-8], %rcx    # nm
    mov %r9, %rdx        # i... wait, i is in r9? No, I overwrote r9.
    # Let me use a separate register for i.

# I realize my register management is getting confused. Let me use dedicated registers for loop indices and be very explicit.

    .text
    .globl mm3
    .type mm3, @function
mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp

    # Save args
    mov %rdi, %r12     # ni
    mov %rsi, %r13     # nj
    mov %rdx, %r14     # nk
    mov %rcx, %r15     # nl
    mov %r8, %rax      # nm
    mov %r9, %rbx      # E
    mov [rbp+8], %r10    # A
    mov [rbp+16], %r11   # B
    mov [rbp+24], %rax   # F
    mov [rbp+32], %rcx   # C
    mov [rbp+40], %rdx   # D
    mov [rbp+48], %rsi   # G
    mov %rax, [rbp-8]    # nm

    # ---- E = A * B ----
    # i: r10, k: r9, j: r11
    xor %r10, %r10
.L_e_i:
    # row_E = E + i*nj*8
    mov %r10, %rax
    mov %r13, %rdx
    mul %rdx
    shl %rdx, 3
    lea (%rbx,%rdx), %r8

    # Zero row
    mov %r13, %rax
    xor %r9, %r9
.L_e_zero:
    cmp $4, %rax
    jle .L_e_zero_r
    vmovapd .LC0(%rip), %ymm0
    vmovapd %ymm0, (%r8,%r9)
    add $4, %r9
    sub $4, %rax
    vzeroupper
    jmp .L_e_zero
.L_e_zero_r:
    test %rax, %rax
    je .L_e_k
    movsd .LC0(%rip), %xmm0
.L_e_zero_r2:
    test %rax, %rax
    je .L_e_k
    movsd %xmm0, (%r8,%r9,8)
    inc %r9
    dec %rax
    jmp .L_e_zero_r2

.L_e_k:
    xor %r9, %r9
.L_e_kc:
    cmp %r14, %r9
    jge .L_e_iinc
    # a = A[i][k]
    mov %r10, %rax     # A ptr
    mov %r10, %rdx     # i
    mov %r14, %rcx     # nk
    mul %rcx
    add %r9, %rdx
    lea (%rax,%rdx,8), %rax
    vbroadcastsd (%rax), %ymm0

    # B row
    mov [rbp+16], %rax
    mov %r9, %rdx
    mov %r13, %rcx
    mul %rcx
    shl %rdx, 3
    add %rax, %rdx

    mov %r13, %rax
    xor %r11, %r11
.L_e_j:
    cmp $4, %rax
    jle .L_e_jr
    vmovupd (%r11,%rdx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%r11,%r8), %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%r8)
    add $4, %r11
    sub $4, %rax
    vzeroupper
    jmp .L_e_j
.L_e_jr:
    test %rax, %rax
    je .L_e_kn
    movsd %xmm0, %xmm1
.L_e_jr2:
    test %rax, %rax
    je .L_e_kn
    movsd (%r11,%rdx), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r11,%r8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r11,%r8)
    inc %r11
    dec %rax
    jmp .L_e_jr2
.L_e_kn:
    inc %r9
    jmp .L_e_kc
.L_e_iinc:
    inc %r10
    cmp %r12, %r10
    jl .L_e_i

    # ---- F = C * D ----
    mov [rbp+24], %rbx   # F
    mov [rbp+32], %r10   # C
    mov [rbp+40], %r11   # D
    mov [rbp-8], %r12    # nm

    xor %r9, %r9         # i
.L_f_i:
    mov %r9, %rax
    mov %r15, %rdx
    mul %rdx
    shl %rdx, 3
    lea (%rbx,%rdx), %r8

    mov %r15, %rax
    xor %r10, %r10
.L_f_zero:
    cmp $4, %rax
    jle .L_f_zero_r
    vmovapd .LC0(%rip), %ymm0
    vmovapd %ymm0, (%r8,%r10)
    add $4, %r10
    sub $4, %rax
    vzeroupper
    jmp .L_f_zero
.L_f_zero_r:
    test %rax, %rax
    je .L_f_k
    movsd .LC0(%rip), %xmm0
.L_f_zero_r2:
    test %rax, %rax
    je .L_f_k
    movsd %xmm0, (%r8,%r10,8)
    inc %r10
    dec %rax
    jmp .L_f_zero_r2

.L_f_k:
    xor %r11, %r11       # k
.L_f_kc:
    cmp %r12, %r11
    jge .L_f_iinc
    # c = C[i][k]
    mov [rbp-8], %rax    # nm
    mov %r9, %rdx        # i
    mul %rax
    add %r11, %rdx
    lea (%r10,%rdx,8), %rax   # Wait, r10 is C ptr? No, r10 was used for zero offset.
    # C ptr is at [rbp+32], which I stored in r10? No, I stored C in r10 earlier? Let me check.
    # mov [rbp+32], %r10  # C -> r10. Yes, r10 = C.
    # But I overwrote r10 in the zero loop. Let me reload.
    mov [rbp+32], %r10   # reload C ptr
    mov %r9, %rax        # i
    mov [rbp-8], %rdx    # nm
    mul %rdx
    add %r11, %rax
    lea (%r10,%rax,8), %rax
    vbroadcastsd (%rax), %ymm0

    # D row
    mov [rbp+40], %rax
    mov %r11, %rdx
    mov %r15, %rcx
    mul %rcx
    shl %rdx, 3
    add %rax, %rdx

    mov %r15, %rax
    xor %r10, %r10
.L_f_j:
    cmp $4, %rax
    jle .L_f_jr
    vmovupd (%r10,%rdx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%r10,%r8), %ymm1, %ymm1
    vmovupd %ymm1, (%r10,%r8)
    add $4, %r10
    sub $4, %rax
    vzeroupper
    jmp .L_f_j
.L_f_jr:
    test %rax, %rax
    je .L_f_kn
    movsd %xmm0, %xmm1
.L_f_jr2:
    test %rax, %rax
    je .L_f_kn
    movsd (%r10,%rdx), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r10,%r8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r10,%r8)
    inc %r10
    dec %rax
    jmp .L_f_jr2
.L_f_kn:
    inc %r11
    jmp .L_f_kc
.L_f_iinc:
    inc %r9
    cmp %r13, %r9
    jl .L_f_i

    # ---- G = E * F ----
    # E is rbx, F is [rbp+24], G is [rbp+48]
    mov [rbp+48], %r10   # G
    mov [rbp+24], %r11   # F
    # E is still in rbx

    xor %r9, %r9         # i
.L_g_i:
    mov %r9, %rax
    mov %r15, %rdx
    mul %rdx
    shl %rdx, 3
    lea (%r10,%rdx), %r8

    mov %r15, %rax
    xor %r11, %r11
.L_g_zero:
    cmp $4, %rax
    jle .L_g_zero_r
    vmovapd .LC0(%rip), %ymm0
    vmovapd %ymm0, (%r8,%r11)
    add $4, %r11
    sub $4, %rax
    vzeroupper
    jmp .L_g_zero
.L_g_zero_r:
    test %rax, %rax
    je .L_g_k
    movsd .LC0(%rip), %xmm0
.L_g_zero_r2:
    test %rax, %rax
    je .L_g_k
    movsd %xmm0, (%r8,%r11,8)
    inc %r11
    dec %rax
    jmp .L_g_zero_r2

.L_g_k:
    xor %r11, %r11       # k
.L_g_kc:
    cmp %r13, %r11       # nj
    jge .L_g_iinc
    # e = E[i][k]
    mov %rbx, %rax
    mov %r9, %rdx
    mov %r13, %rcx
    mul %rcx
    add %r11, %rax
    lea (%rax,%rax,8), %rax   # Wrong. Should be (%rax) with shift
    # E[i][k] = E + (i*nj + k) * 8
    # I already have i*nj + k in rax? No.
    mov %r9, %rax
    mov %r13, %rdx
    mul %rdx
    add %r11, %rax
    lea (%rbx,%rax,8), %rax
    vbroadcastsd (%rax), %ymm0

    # F row
    mov %r11, %rax
    mov %r15, %rdx
    mul %rdx
    shl %rdx, 3
    lea (%r11,%rdx), %rdx     # F + k*nl*8, but r11 is k... wait, r11 is k but I need F ptr
    # F ptr is in r11? No, I stored F in r11. But I'm using r11 as k counter. Conflict.

# I'm making too many mistakes with register conflicts. Let me be very systematic.

    .text
    .globl mm3
    .type mm3, @function
mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp

    mov %rdi, %r12    # ni
    mov %rsi, %r13    # nj
    mov %rdx, %r14    # nk
    mov %rcx, %r15    # nl
    mov %r8, %rax
    mov %r9, %rbx
    mov [rbp+8], %r10
    mov [rbp+16], %r11
    mov [rbp+24], %rax
    mov [rbp+32], %rcx
    mov [rbp+40], %rdx
    mov [rbp+48], %rsi
    mov %rax, [rbp-8]

    # E = A * B
    # i: %r10, k: %r9, j: %r11
    # E: %rbx, A: [%rbp+8], B: [%rbp+16]
    # ni: %r12, nj: %r13, nk: %r14
    xor %r10, %r10
.L_ei:
    mov %r10, %rax
    mov %r13, %rdx
    mul %rdx
    shl %rdx, 3
    lea (%rbx,%rdx), %r8

    mov %r13, %rax
    xor %r9, %r9
.L_ze:
    cmp $4, %rax
    jle .L_ze_r
    vmovapd .LC0(%rip), %ymm0
    vmovapd %ymm0, (%r8,%r9)
    add $4, %r9
    sub $4, %rax
    vzeroupper
    jmp .L_ze
.L_ze_r:
    test %rax, %rax
    je .L_ek
    movsd .LC0(%rip), %xmm0
.L_ze_r2:
    test %rax, %rax
    je .L_ek
    movsd %xmm0, (%r8,%r9,8)
    inc %r9
    dec %rax
    jmp .L_ze_r2

.L_ek:
    xor %r9, %r9
.L_ekc:
    cmp %r14, %r9
    jge .L_eii
    mov [rbp+8], %rax
    mov %r10, %rdx
    mov %r14, %rcx
    mul %rcx
    add %r9, %rdx
    lea (%rax,%rdx,8), %rax
    vbroadcastsd (%rax), %ymm0
    mov [rbp+16], %rax
    mov %r9, %rdx
    mov %r13, %rcx
    mul %rcx
    shl %rdx, 3
    add %rax, %rdx
    mov %r13, %rax
    xor %r11, %r11
.L_ej:
    cmp $4, %rax
    jle .L_ejr
    vmovupd (%r11,%rdx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%r11,%r8), %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%r8)
    add $4, %r11
    sub $4, %rax
    vzeroupper
    jmp .L_ej
.L_ejr:
    test %rax, %rax
    je .L_ekn
    movsd %xmm0, %xmm1
.L_ejr2:
    test %rax, %rax
    je .L_ekn
    movsd (%r11,%rdx), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r11,%r8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r11,%r8)
    inc %r11
    dec %rax
    jmp .L_ejr2
.L_ekn:
    inc %r9
    jmp .L_ekc
.L_eii:
    inc %r10
    cmp %r12, %r10
    jl .L_ei

    # F = C * D
    # i: %r9, k: %r11, j: %r10
    # F: [%rbp+24], C: [%rbp+32], D: [%rbp+40]
    # nj: %r13, nm: [%rbp-8], nl: %r15
    mov [rbp-8], %rax   # nm
    xor %r9, %r9
.L_fi:
    mov %r9, %rax
    mov %r15, %rdx
    mul %rdx
    shl %rdx, 3
    lea (%rax,%rdx), %r8   # Wait, F ptr is at [rbp+24]
    mov [rbp+24], %rax     # reload F
    lea (%rax,%rdx), %r8
    mov %r15, %rax
    xor %r11, %r11
.L_zf:
    cmp $4, %rax
    jle .L_zf_r
    vmovapd .LC0(%rip), %ymm0
    vmovapd %ymm0, (%r8,%r11)
    add $4, %r11
    sub $4, %rax
    vzeroupper
    jmp .L_zf
.L_zf_r:
    test %rax, %rax
    je .L_fk
    movsd .LC0(%rip), %xmm0
.L_zf_r2:
    test %rax, %rax
    je .L_fk
    movsd %xmm0, (%r8,%r11,8)
    inc %r11
    dec %rax
    jmp .L_zf_r2

.L_fk:
    xor %r11, %r11
.L_fkc:
    cmp %rax, %r11        # rax has nm
    jge .L_fii
    mov [rbp+32], %rax    # C
    mov [rbp-8], %rcx     # nm
    mov %r9, %rdx         # i
    mul %rcx
    add %r11, %rdx
    lea (%rax,%rdx,8), %rax
    vbroadcastsd (%rax), %ymm0
    mov [rbp+40], %rax    # D
    mov %r11, %rdx        # k
    mov %r15, %rcx        # nl
    mul %rcx
    shl %rdx, 3
    add %rax, %rdx
    mov %r15, %rax
    xor %r10, %r10
.L_fj:
    cmp $4, %rax
    jle .L_fjr
    vmovupd (%r10,%rdx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%r10,%r8), %ymm1, %ymm1
    vmovupd %ymm1, (%r10,%r8)
    add $4, %r10
    sub $4, %rax
    vzeroupper
    jmp .L_fj
.L_fjr:
    test %rax, %rax
    je .L_fkn
    movsd %xmm0, %xmm1
.L_fjr2:
    test %rax, %rax
    je .L_fkn
    movsd (%r10,%rdx), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r10,%r8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r10,%r8)
    inc %r10
    dec %rax
    jmp .L_fjr2
.L_fkn:
    inc %r11
    jmp .L_fkc
.L_fii:
    inc %r9
    cmp %r13, %r9
    jl .L_fi

    # G = E * F
    # i: %r9, k: %r11, j: %r10
    # E: %rbx, F: [%rbp+24], G: [%rbp+48]
    # ni: %r12, nj: %r13, nl: %r15
    mov [rbp+48], %r10    # G
    mov [rbp+24], %r11    # F
    xor %r9, %r9
.L_gi:
    mov %r9, %rax
    mov %r15, %rdx
    mul %rdx
    shl %rdx, 3
    lea (%r10,%rdx), %r8
    mov %r15, %rax
    xor %r11, %r11
.L_zg:
    cmp $4, %rax
    jle .L_zg_r
    vmovapd .LC0(%rip), %ymm0
    vmovapd %ymm0, (%r8,%r11)
    add $4, %r11
    sub $4, %rax
    vzeroupper
    jmp .L_zg
.L_zg_r:
    test %rax, %rax
    je .L_gk
    movsd .LC0(%rip), %xmm0
.L_zg_r2:
    test %rax, %rax
    je .L_gk
    movsd %xmm0, (%r8,%r11,8)
    inc %r11
    dec %rax
    jmp .L_zg_r2

.L_gk:
    xor %r11, %r11
.L_gkc:
    cmp %r13, %r11
    jge .L_gii
    # e = E[i][k]
    mov %rbx, %rax
    mov %r9, %rdx
    mov %r13, %rcx
    mul %rcx
    add %r11, %rax
    lea (%rax,%rax,8), %rax   # Still wrong
    mov %r9, %rax
    mov %r13, %rdx
    mul %rdx
    add %r11, %rax
    lea (%rbx,%rax,8), %rax
    vbroadcastsd (%rax), %ymm0
    # F row
    mov %r11, %rax
    mov %r15, %rdx
    mul %rdx
    shl %rdx, 3
    add %r11, %rdx    # Wrong, need F ptr
    # F ptr is in r11? No, r11 is k. Let me reload.
    mov [rbp+24], %rax  # F
    mov %r11, %rdx
    mov %r15, %rcx
    mul %rcx
    shl %rdx, 3
    add %rax, %rdx
    mov %r15, %rax
    xor %r10, %r10
.L_gj:
    cmp $4, %rax
    jle .L_gjr
    vmovupd (%r10,%rdx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%r10,%r8), %ymm1, %ymm1
    vmovupd %ymm1, (%r10,%r8)
    add $4, %r10
    sub $4, %rax
    vzeroupper
    jmp .L_gj
.L_gjr:
    test %rax, %rax
    je .L_gkn
    movsd %xmm0, %xmm1
.L_gjr2:
    test %rax, %rax
    je .L_gkn
    movsd (%r10,%rdx), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r10,%r8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r10,%r8)
    inc %r10
    dec %rax
    jmp .L_gjr2
.L_gkn:
    inc %r11
    jmp .L_gkc
.L_gii:
    inc %r9
    cmp %r12, %r9
    jl .L_gi

    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .section .rodata
.LC0:
    .zero 32

    .section .note.GNU-stack,"",@progbits

I realize my address calculations are buggy in several places. Let me carefully rewrite the final version with correct address arithmetic.

