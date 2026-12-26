.globl mvt
mvt:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx          # Must preserve rbx as well
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments into callee-saved registers
    movq %rdi, %r12          # n
    movq %rsi, %r13          # x1 (original pointer)
    movq %rdx, %r14          # x2 (original pointer)
    movq %r9, %r15           # A (original pointer)

    # ---- First pass: x1 = x1 + A * y_1 ----
    # r12 = n, r13 = x1, r14 = x2, r15 = A
    # rcx = y_1, r8 = y_2
    # Use rsi = current x1 pointer, r9 = current A pointer
    movq %r13, %rsi          # rsi = x1 pointer
    movq %r15, %r9           # r9 = A pointer
    xorq %r10, %r10          # i = 0 (row index)

.L_outer1:
    cmpq %r12, %r10
    jge .L_end1              # if i >= n, done

    # Compute row sum = sum_{j=0}^{n-1} A[i*n+j] * y_1[j]
    # Use ymm0 as accumulator, zero it
    vxorpd %ymm0, %ymm0, %ymm0

    # r11 = j (column index), starting at 0
    xorq %r11, %r11
    movq %r9, %rax           # rax = current row pointer (A + i*n)

    # Vector loop: process 4 columns at a time
.L_inner1_vec:
    leaq 4(%r11), %rbx
    cmpq %r12, %rbx
    jg .L_inner1_scalar_prep # if j+4 > n, go scalar

    # Load 4 y_1[j..j+3]
    vmovupd (%rcx,%r11,8), %ymm1
    # Load 4 A[i*n+j .. +3]
    vmovupd (%rax,%r11,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    addq $4, %r11
    jmp .L_inner1_vec

.L_inner1_scalar_prep:
    # Handle remainder: scalar
.L_inner1_scalar:
    cmpq %r12, %r11
    jge .L_inner1_done
    movsd (%rcx,%r11,8), %xmm1
    movsd (%rax,%r11,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %r11
    jmp .L_inner1_scalar

.L_inner1_done:
    # Horizontal sum of ymm0
    # Extract lanes: ymm0 = [d0, d1, d2, d3]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [d2, d3]
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [d0+d2, d1+d3]
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0 = [sum, sum]

    # Add to x1[i]
    movsd (%rsi), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi)

    # Move to next row: advance A by n*8 bytes
    movq %r12, %rax
    shlq $3, %rax            # *8
    addq %rax, %r9
    addq $8, %rsi            # next x1 element
    incq %r10
    jmp .L_outer1

.L_end1:

    # ---- Second pass: x2 = x2 + A^T * y_2 ----
    # Equivalent to: for i in rows: for j in cols: x2[j] += A[i*n+j] * y_2[i]
    # Use rdx = x2, r8 = y_2, r15 = A
    movq %r14, %rdx          # x2
    movq %r15, %r9           # A (reset)
    xorq %r10, %r10          # i (row index)

.L_outer2:
    cmpq %r12, %r10
    jge .L_end2              # if i >= n, done

    # Broadcast y_2[i] scalar to ymm0
    vbroadcastsd (%r8,%r10,8), %ymm0

    # Pointer to current row of A
    movq %r9, %rax           # A + i*n
    # j = 0
    xorq %r11, %r11

.L_inner2_vec:
    leaq 4(%r11), %rbx
    cmpq %r12, %rbx
    jg .L_inner2_scalar_prep

    # Load 4 A[i*n+j.. +3]
    vmovupd (%rax,%r11,8), %ymm1
    # Load 4 x2[j..j+3]
    vmovupd (%rdx,%r11,8), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r11,8)

    addq $4, %r11
    jmp .L_inner2_vec

.L_inner2_scalar_prep:
.L_inner2_scalar:
    cmpq %r12, %r11
    jge .L_inner2_done
    movsd (%rax,%r11,8), %xmm1
    movsd (%rdx,%r11,8), %xmm2
    movsd (%r8,%r10,8), %xmm3
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rdx,%r11,8)
    incq %r11
    jmp .L_inner2_scalar

.L_inner2_done:
    # Next row: advance A by n*8, x2 remains, i++
    movq %r12, %rax
    shlq $3, %rax
    addq %rax, %r9
    incq %r10
    jmp .L_outer2

.L_end2:

    # Restore and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
