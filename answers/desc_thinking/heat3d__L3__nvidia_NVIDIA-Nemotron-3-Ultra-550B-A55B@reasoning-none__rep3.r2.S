.section .text
.global heat3d
.type heat3d, @function

heat3d:
    # ----------------------------------------------------------
    # Register allocation (System V AMD64 ABI):
    # Callee-saved (must preserve): rbx, rbp, r12-r15
    # Caller-saved (free): rax, rcx, rdx, rsi, rdi, r8-r11
    # ----------------------------------------------------------
    # r12 = tsteps (constant)
    # r13 = n      (constant)
    # r14 = A_base (constant)
    # r15 = B_base (constant)
    # rbx = i (outer loop)
    # rbp = j (middle loop)
    # r10 = n2 = n*n (precomputed)
    # ----------------------------------------------------------

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        # tsteps
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # B

    # --- constants in YMM registers ---
    # ymm1 = 0.125
    movl    $0x3FC00000, %eax
    vmovq   %rax, %xmm0
    vpunpckldq %xmm0, %xmm0, %xmm0
    vperm2f128 $0, %ymm0, %ymm0, %ymm1

    # ymm2 = 0.25
    movl    $0x3FD00000, %eax
    vmovq   %rax, %xmm0
    vpunpckldq %xmm0, %xmm0, %xmm0
    vperm2f128 $0, %ymm0, %ymm0, %ymm2

    # ymm3 = 1.0
    movl    $0x3FF00000, %eax
    vmovq   %rax, %xmm0
    vpunpckldq %xmm0, %xmm0, %xmm0
    vperm2f128 $0, %ymm0, %ymm0, %ymm3

    # n2 = n*n
    movq    %r13, %rax
    imulq   %r13, %rax
    movq    %rax, %r10        # r10 = n2 (caller-saved, but we don't call functions)

    testq   %r12, %r12
    jle     .Lend

# ====================================================================
# MAIN TIME-STEP LOOP
# ====================================================================
.Ltstep_loop:
    # ----------------------------------------------------------------
    # Phase 1: read A (r14), write B (r15)
    # ----------------------------------------------------------------
    movq    $1, %rbx                # i = 1
.L_i_loop_1:
    # i < n-1 ?
    leaq    -1(%r13), %rax          # n-1
    cmpq    %rax, %rbx
    jge     .L_i_loop_1_end

    movq    $1, %rbp                # j = 1
.L_j_loop_1:
    leaq    -1(%r13), %rax          # n-1
    cmpq    %rax, %rbp
    jge     .L_j_loop_1_end

    # ----- base index = (i*n + j)*n -----
    movq    %rbx, %rax
    imulq   %r13, %rax              # i*n
    addq    %rbp, %rax              # i*n + j
    imulq   %r13, %rax              # (i*n + j)*n
    leaq    (%r14,%rax,8), %r8      # r8  = &A[i][j][0] (current)
    leaq    (%r15,%rax,8), %r9      # r9  = &B[i][j][0] (output)

    # ----- A[i-1][j][0] -----
    leaq    -1(%rbx), %rax          # i-1
    imulq   %r13, %rax
    addq    %rbp, %rax
    imulq   %r13, %rax
    leaq    (%r14,%rax,8), %rsi     # rsi = A[i-1][j]

    # ----- A[i+1][j][0] -----
    leaq    1(%rbx), %rax           # i+1
    imulq   %r13, %rax
    addq    %rbp, %rax
    imulq   %r13, %rax
    leaq    (%r14,%rax,8), %rdi     # rdi = A[i+1][j]

    # ----- A[i][j-1][0] -----
    movq    %rbx, %rax
    imulq   %r13, %rax              # i*n
    leaq    -1(%rbp), %rcx          # j-1
    addq    %rcx, %rax
    imulq   %r13, %rax
    leaq    (%r14,%rax,8), %r11     # r11 = A[i][j-1]

    # ----- A[i][j+1][0] -----
    movq    %rbx, %rax
    imulq   %r13, %rax              # i*n
    leaq    1(%rbp), %rcx           # j+1
    addq    %rcx, %rax
    imulq   %r13, %rax
    leaq    (%r14,%rax,8), %rcx     # rcx = A[i][j+1] (caller-saved)

    # ----------------------------------------------------------------
    # Vectorised k-loop (4 doubles per iteration)
    # k runs 1 .. n-2  =>  last vector starts at n-4 (0-based)
    # ----------------------------------------------------------------
    movq    $1, %rax                # k = 1
.L_k_loop_1:
    leaq    -3(%r13), %rdx          # n-3
    cmpq    %rdx, %rax
    jg      .L_k_loop_1_end

    # Offsets in bytes
    leaq    (%rax,%rax,8), %rdx     # rdx = k*8  (since sizeof(double)=8)

    # ---- load current plane (4 doubles) ----
    vmovupd (%r8,%rdx), %ymm0       # A[i][j][k..k+3]

    # ---- neighbours in i direction ----
    vmovupd (%rsi,%rdx), %ymm4      # A[i-1][j][k..k+3]
    vmovupd (%rdi,%rdx), %ymm5      # A[i+1][j][k..k+3]
    vaddpd  %ymm5, %ymm4, %ymm4     # i-1 + i+1
    vsubpd  %ymm0, %ymm4, %ymm4     # (i-1+i+1) - 2*current  (using fma would be 1 instr)
    vfmadd231pd %ymm2, %ymm0, %ymm4 # + 0.25*current  -> 0.25*current + 0.125*(i-1+i+1-2*current) ?
    # Actually we want 0.125 * (i-1 + i+1 - 2*current)
    # Let's recompute cleanly:
    vaddpd  %ymm5, %ymm4, %ymm4     # i-1 + i+1
    vsubpd  %ymm0, %ymm4, %ymm4     # i-1 + i+1 - 2*current  (ymm0 still current)
    vsubpd  %ymm0, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4     # * 0.125  -> d2i

    # ---- neighbours in j direction ----
    vmovupd (%r11,%rdx), %ymm5      # A[i][j-1][k..k+3]
    vmovupd (%rcx,%rdx), %ymm6      # A[i][j+1][k..k+3]
    vaddpd  %ymm6, %ymm5, %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5
    vmulpd  %ymm1, %ymm5, %ymm5     # d2j

    # ---- neighbours in k direction (k-1, k+1) ----
    # k-1
    leaq    -8(%r8,%rdx), %rdx      # address of k-1
    vmovupd (%rdx), %ymm6
    # k+4 (since k+1 for the 4th element is k+4)
    leaq    32(%r8,%rax,8), %rdx    # r8 + (k+4)*8
    vmovupd (%rdx), %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vsubpd  %ymm0, %ymm6, %ymm6
    vsubpd  %ymm0, %ymm6, %ymm6
    vmulpd  %ymm1, %ymm6, %ymm6     # d2k

    # ---- accumulate ----
    vaddpd  %ymm5, %ymm4, %ymm4     # d2i + d2j
    vaddpd  %ymm6, %ymm4, %ymm4     # + d2k
    vaddpd  %ymm0, %ymm4, %ymm4     # + current

    # ---- store to B ----
    leaq    (%r9,%rax,8), %rdx
    vmovupd %ymm4, (%rdx)

    addq    $4, %rax
    jmp     .L_k_loop_1

.L_k_loop_1_end:
    # ----- scalar tail for k = rax .. n-2 -----
.L_k_tail_1:
    leaq    -1(%r13), %rdx          # n-1
    cmpq    %rdx, %rax
    jge     .L_k_tail_1_end

    # load current
    vmovsd  (%r8,%rax,8), %xmm0

    # i neighbours
    vmovsd  (%rsi,%rax,8), %xmm4
    vmovsd  (%rdi,%rax,8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vsubsd  %xmm0, %xmm4, %xmm4
    vsubsd  %xmm0, %xmm4, %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4     # xmm1 low 64 bits = 0.125

    # j neighbours
    vmovsd  (%r11,%rax,8), %xmm5
    vmovsd  (%rcx,%rax,8), %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5

    # k neighbours
    vmovsd  -8(%r8,%rax,8), %xmm6
    vmovsd  8(%r8,%rax,8), %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vsubsd  %xmm0, %xmm6, %xmm6
    vsubsd  %xmm0, %xmm6, %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6

    vaddsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm6, %xmm4, %xmm4
    vaddsd  %xmm0, %xmm4, %xmm4

    vmovsd  %xmm4, (%r9,%rax,8)

    incq    %rax
    jmp     .L_k_tail_1

.L_k_tail_1_end:
    incq    %rbp
    jmp     .L_j_loop_1

.L_j_loop_1_end:
    incq    %rbx
    jmp     .L_i_loop_1

.L_i_loop_1_end:

    # ----------------------------------------------------------------
    # Phase 2: read B (r15), write A (r14)
    # ----------------------------------------------------------------
    movq    $1, %rbx                # i = 1
.L_i_loop_2:
    leaq    -1(%r13), %rax
    cmpq    %rax, %rbx
    jge     .L_i_loop_2_end

    movq    $1, %rbp                # j = 1
.L_j_loop_2:
    leaq    -1(%r13), %rax
    cmpq    %rax, %rbp
    jge     .L_j_loop_2_end

    # base index
    movq    %rbx, %rax
    imulq   %r13, %rax
    addq    %rbp, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %r8      # r8  = &B[i][j][0] (current)
    leaq    (%r14,%rax,8), %r9      # r9  = &A[i][j][0] (output)

    # B[i-1][j]
    leaq    -1(%rbx), %rax
    imulq   %r13, %rax
    addq    %rbp, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %rsi

    # B[i+1][j]
    leaq    1(%rbx), %rax
    imulq   %r13, %rax
    addq    %rbp, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %rdi

    # B[i][j-1]
    movq    %rbx, %rax
    imulq   %r13, %rax
    leaq    -1(%rbp), %rcx
    addq    %rcx, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %r11

    # B[i][j+1]
    movq    %rbx, %rax
    imulq   %r13, %rax
    leaq    1(%rbp), %rcx
    addq    %rcx, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %rcx

    movq    $1, %rax                # k = 1
.L_k_loop_2:
    leaq    -3(%r13), %rdx
    cmpq    %rdx, %rax
    jg      .L_k_loop_2_end

    leaq    (%rax,%rax,8), %rdx

    vmovupd (%r8,%rdx), %ymm0

    vmovupd (%rsi,%rdx), %ymm4
    vmovupd (%rdi,%rdx), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vsubpd  %ymm0, %ymm4, %ymm4
    vsubpd  %ymm0, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4

    vmovupd (%r11,%rdx), %ymm5
    vmovupd (%rcx,%rdx), %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5
    vmulpd  %ymm1, %ymm5, %ymm5

    leaq    -8(%r8,%rdx), %rdx
    vmovupd (%rdx), %ymm6
    leaq    32(%r8,%rax,8), %rdx
    vmovupd (%rdx), %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vsubpd  %ymm0, %ymm6, %ymm6
    vsubpd  %ymm0, %ymm6, %ymm6
    vmulpd  %ymm1, %ymm6, %ymm6

    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm0, %ymm4, %ymm4

    leaq    (%r9,%rax,8), %rdx
    vmovupd %ymm4, (%rdx)

    addq    $4, %rax
    jmp     .L_k_loop_2

.L_k_loop_2_end:
.L_k_tail_2:
    leaq    -1(%r13), %rdx
    cmpq    %rdx, %rax
    jge     .L_k_tail_2_end

    vmovsd  (%r8,%rax,8), %xmm0

    vmovsd  (%rsi,%rax,8), %xmm4
    vmovsd  (%rdi,%rax,8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vsubsd  %xmm0, %xmm4, %xmm4
    vsubsd  %xmm0, %xmm4, %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4

    vmovsd  (%r11,%rax,8), %xmm5
    vmovsd  (%rcx,%rax,8), %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5

    vmovsd  -8(%r8,%rax,8), %xmm6
    vmovsd  8(%r8,%rax,8), %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vsubsd  %xmm0, %xmm6, %xmm6
    vsubsd  %xmm0, %xmm6, %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6

    vaddsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm6, %xmm4, %xmm4
    vaddsd  %xmm0, %xmm4, %xmm4

    vmovsd  %xmm4, (%r9,%rax,8)

    incq    %rax
    jmp     .L_k_tail_2

.L_k_tail_2_end:
    incq    %rbp
    jmp     .L_j_loop_2

.L_j_loop_2_end:
    incq    %rbx
    jmp     .L_i_loop_2

.L_i_loop_2_end:

    decq    %r12
    jnz     .Ltstep_loop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size heat3d, .-heat3d
