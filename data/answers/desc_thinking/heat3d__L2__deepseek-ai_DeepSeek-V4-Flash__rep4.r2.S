    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14          # tsteps
    movq %rsi, %r13          # n
    movq %rdx, %rbx          # A
    movq %rcx, %r12          # B

    # n^2
    movq %r13, %rax
    imulq %r13, %rax
    movq %rax, %r15          # n^2

    # 0.125 constant
    movsd .LC025(%rip), %xmm15

.Louter_tsteps:
    # First half: compute B from A
    movq $1, %rsi            # i loop

.Li_loop1:
    movq %rsi, %rax
    imulq %r15, %rax         # i * n^2
    addq %rbx, %rax          # A + i*n^2
    movq %rax, %r10          # base pointer for A plane i

    movq $1, %rdi            # j loop

.Lj_loop1:
    movq %rdi, %rax
    imulq %r13, %rax         # j * n
    addq %r10, %rax          # A + i*n^2 + j*n
    movq %rax, %r11          # base pointer for A row (i,j)

    movq $1, %rbp            # k loop

.Lk_loop1:
    movq %r11, %rax
    leaq (%rax,%rbp,8), %rax # &A[i][j][k]

    # Center
    movsd (%rax), %xmm0

    # A[i+1][j][k]
    movq %r15, %r9
    shlq $3, %r9
    movsd (%rax,%r9), %xmm1
    # A[i-1][j][k]
    negq %r9
    movsd (%rax,%r9), %xmm2

    # A[i][j+1][k]
    movq %r13, %r9
    shlq $3, %r9
    movsd (%rax,%r9), %xmm3
    # A[i][j-1][k]
    negq %r9
    movsd (%rax,%r9), %xmm4

    # A[i][j][k+1]
    movsd 8(%rax), %xmm5
    # A[i][j][k-1]
    movsd -8(%rax), %xmm6

    # D_i = A[i+1] - 2*A[i] + A[i-1]
    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm2
    addsd %xmm2, %xmm1

    # D_j
    subsd %xmm0, %xmm3
    subsd %xmm0, %xmm4
    addsd %xmm4, %xmm3

    # D_k
    subsd %xmm0, %xmm5
    subsd %xmm0, %xmm6
    addsd %xmm6, %xmm5

    # Sum D's
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1

    # Multiply by 0.125
    mulsd %xmm15, %xmm1

    # B[i][j][k] = A + result
    addsd %xmm0, %xmm1

    # Compute B offset
    movq %rsi, %rax
    imulq %r15, %rax
    movq %rdi, %rcx
    imulq %r13, %rcx
    addq %rcx, %rax
    addq %rbp, %rax
    leaq (%r12,%rax,8), %r9
    movsd %xmm1, (%r9)

    incq %rbp
    movq %r13, %rax
    subq $2, %rax
    cmpq %rax, %rbp
    jle .Lk_loop1

    incq %rdi
    cmpq %rax, %rdi
    jle .Lj_loop1

    incq %rsi
    cmpq %rax, %rsi
    jle .Li_loop1

    # Copy B to A (full copy, including boundaries—they are unchanged)
    movq %r13, %rax
    imulq %r13, %rax
    imulq %r13, %rax
    shlq $3, %rax
    movq %r12, %rsi
    movq %rbx, %rdi
    movq %rax, %rcx
    rep movsb

    # Second half: compute A from B (same stencil, roles swapped)
    # Now A = old B, B = old A (but we want to write to A)
    # We can do the same loop but reading from B and writing to A.
    # However, we can simply run the same computation with A and B swapped.
    # So we exchange pointers each iteration.
    xchgq %rbx, %r12

    # Second stencil update (now reads from new A = old B, writes to new B = old A)
    movq $1, %rsi            # i loop

.Li_loop2:
    movq %rsi, %rax
    imulq %r15, %rax         # i * n^2
    addq %rbx, %rax          # A (which is old B) + i*n^2
    movq %rax, %r10

    movq $1, %rdi            # j loop

.Lj_loop2:
    movq %rdi, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movq %rax, %r11

    movq $1, %rbp            # k loop

.Lk_loop2:
    movq %r11, %rax
    leaq (%rax,%rbp,8), %rax

    movsd (%rax), %xmm0

    # i+1
    movq %r15, %r9
    shlq $3, %r9
    movsd (%rax,%r9), %xmm1
    # i-1
    negq %r9
    movsd (%rax,%r9), %xmm2

    # j+1
    movq %r13, %r9
    shlq $3, %r9
    movsd (%rax,%r9), %xmm3
    # j-1
    negq %r9
    movsd (%rax,%r9), %xmm4

    # k+1, k-1
    movsd 8(%rax), %xmm5
    movsd -8(%rax), %xmm6

    # D_i
    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm2
    addsd %xmm2, %xmm1

    # D_j
    subsd %xmm0, %xmm3
    subsd %xmm0, %xmm4
    addsd %xmm4, %xmm3

    # D_k
    subsd %xmm0, %xmm5
    subsd %xmm0, %xmm6
    addsd %xmm6, %xmm5

    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    mulsd %xmm15, %xmm1
    addsd %xmm0, %xmm1

    # Write to B (which is old A)
    movq %rsi, %rax
    imulq %r15, %rax
    movq %rdi, %rcx
    imulq %r13, %rcx
    addq %rcx, %rax
    addq %rbp, %rax
    leaq (%r12,%rax,8), %r9
    movsd %xmm1, (%r9)

    incq %rbp
    movq %r13, %rax
    subq $2, %rax
    cmpq %rax, %rbp
    jle .Lk_loop2

    incq %rdi
    cmpq %rax, %rdi
    jle .Lj_loop2

    incq %rsi
    cmpq %rax, %rsi
    jle .Li_loop2

    # After second update, we need to swap back so that A is the newest data.
    xchgq %rbx, %r12

    # Decrement tsteps
    decq %r14
    jnz .Louter_tsteps

    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size heat3d, .-heat3d

    .section .rodata
.LC025:
    .double 0.125
