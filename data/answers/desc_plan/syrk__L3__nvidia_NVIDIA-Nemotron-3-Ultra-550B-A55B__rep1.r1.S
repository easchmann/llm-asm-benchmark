.globl syrk
.type syrk, @function

syrk:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Argument handling & invariant setup
    # ------------------------------------------------------------
    # RDI = n, RSI = m, XMM0 = alpha, XMM1 = beta, RDX = C, RCX = A
    movq    %rdi, %r12            # r12 = n
    movq    %rcx, %r13            # r13 = base_A
    movq    %rsi, %r8             # r8  = m
    movq    %r12, %r9             # r9  = n
    salq    $3, %r8               # r8  = m * 8  (m8, byte stride of a row of A)
    salq    $3, %r9               # r9  = n * 8  (n8, byte stride of a row of C)

    # vc = m / 4, rem = m % 4
    movq    %rsi, %r14
    shrq    $2, %r14              # r14 = vc
    movq    %rsi, %r15
    andq    $3, %r15              # r15 = rem

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd  %xmm0, %ymm0    # ymm0 = alpha (4x)
    vbroadcastsd  %xmm1, %ymm1    # ymm1 = beta  (4x)

    # Row pointers for A and C
    movq    %r13, %r10            # r10 = row_i_ptr (A + i*m)
    movq    %rdx, %r11            # r11 = c_row_ptr (C + i*n)

    # Outer loop counter i
    xorq    %rbx, %rbx            # rbx = i = 0

    # ============================================================
    # Outer loop over i = 0 .. n-1
    # ============================================================
.i_loop:
    cmpq    %r12, %rbx
    jge     .i_loop_end

    # Inner loop over j = 0 .. i
    xorq    %rbp, %rbp            # rbp = j = 0
    movq    %r13, %rcx            # rcx = row_j_ptr = base_A (j=0)

.j_loop:
    cmpq    %rbx, %rbp
    jg      .j_loop_end           # exit when j > i

    # ------------------------------------------------------------
    # Compute dot product of row i and row j of A
    # ------------------------------------------------------------
    vxorpd  %ymm2, %ymm2, %ymm2   # ymm2 = vector accumulator (4 doubles)

    movq    %r10, %rsi            # rsi = row_i_k_ptr
    movq    %rcx, %rdi            # rdi = row_j_k_ptr
    xorq    %rax, %rax            # rax = k = 0

    # Vectorized loop (4 doubles per iteration)
.k_loop:
    cmpq    %r14, %rax
    jge     .k_loop_end

    vmovupd (%rsi), %ymm3         # load 4 doubles from A[i][k..k+3]
    vmovupd (%rdi), %ymm4         # load 4 doubles from A[j][k..k+3]
    vfmadd231pd %ymm3, %ymm4, %ymm2   # acc += a_i * a_j

    addq    $32, %rsi             # advance by 4*8 bytes
    addq    $32, %rdi
    incq    %rax
    jmp     .k_loop

.k_loop_end:
    # Horizontal reduction of ymm2 -> xmm2 (low 64 bits holds sum)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2   # xmm2[63:0] = sum of 4 elements

    # Remainder loop (scalar)
    movq    %r15, %rax            # rax = rem
    testq   %rax, %rax
    jz      .rem_done

.rem_loop:
    vmovsd  (%rsi), %xmm3
    vmovsd  (%rdi), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .rem_loop

.rem_done:
    # ------------------------------------------------------------
    # Update C[i][j] = beta*C[i][j] + alpha*dot
    # ------------------------------------------------------------
    leaq    (%r11,%rbp,8), %rdx   # rdx = &C[i][j]

    vmovsd  (%rdx), %xmm3         # load C[i][j]
    vmulsd  %xmm1, %xmm3, %xmm3   # beta * C
    vmulsd  %xmm0, %xmm2, %xmm2   # alpha * dot
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx)         # store result

    # Next j
    addq    %r8, %rcx             # row_j_ptr += m8
    incq    %rbp                  # j++
    jmp     .j_loop

.j_loop_end:
    # Next i
    addq    %r8, %r10             # row_i_ptr += m8
    addq    %r9, %r11             # c_row_ptr += n8
    incq    %rbx                  # i++
    jmp     .i_loop

.i_loop_end:
    # Epilogue: restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
