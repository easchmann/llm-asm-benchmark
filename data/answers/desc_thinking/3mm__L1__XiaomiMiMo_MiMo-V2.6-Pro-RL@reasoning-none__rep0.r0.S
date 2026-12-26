# mm3
# Matrix Multiply (three matrices)
#
# E = A * B (ni x nk . nk x nj) -> ni x nj
# F = C * D (nj x nm . nm x nl) -> nj x nl
# G = E * F (ni x nj . nj x nl) -> ni x nl
#
# All matrices are double precision, row-major.

.globl mm3

.text
.align 16

mm3:
    push   %rbp
    mov    %rsp, %rbp

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:

    # === Computations are organized as follows ===
    # Regs for regular loop work: rbx, rcx (nk), rdx (nl), rsi (nj)
    # Inputs: rdi(=ni), r8(=nm)
    # Work matrices: r9(E), r10(A), r11(B), r12(F), r13(C), r14(D), r15(G)
    # ===========

    # We loop through ni, nj, nk for E = A * B.
    xor    %rbx, %rbx       # i
E_row_loop:
    cmp    %rdi, %rbx
    jge    E_row_loop_done

    xor    %rax, %rax       # j
E_col_loop:
    cmp    %rsi, %rax
    jge    E_col_loop_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %rdx, %rcx       # k
E_mul_loop:
    test   %rcx, %rcx
    jz     E_mul_loop_done

    # r10 is A[i][k]
    mov    %rbx, %r8        # save i in r8 because we're low on regs
    imul   %rdx, %r8
    add    %rax, %r8
    movsd  (%r10,%r8,8), %xmm8 # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # r11 is B[k][j]
    mov    %rax, %r8
    imul   %rsi, %r8
    add    %rcx, %r8
    movsd  (%r11,%r8,8), %xmm9 # B[k][j]
    vbroadcastsd %xmm9, %ymm9

    vfmadd231pd %ymm9, %ymm8, %ymm0
    vfmadd231pd %ymm9, %ymm8, %ymm1
    vfmadd231pd %ymm9, %ymm8, %ymm2
    vfmadd231pd %ymm9, %ymm8, %ymm3
    dec    %rcx
    jmp    E_mul_loop

E_mul_loop_done:
    # Store E[i][j] = 0..3
    addpd  %ymm1, %ymm0
    addpd  %ymm2, %ymm0
    addpd  %ymm3, %ymm0
    haddpd %ymm0, %ymm0
    haddpd %ymm0, %ymm0

    mov    %rbx, %r8
    imul   %rsi, %r8
    add    %rax, %r8
    movsd  %xmm0, (%r9,%r8,8)

    inc    %rax
    jmp    E_col_loop

E_col_loop_done:
    inc    %rbx
    jmp    E_row_loop

E_row_loop_done:
