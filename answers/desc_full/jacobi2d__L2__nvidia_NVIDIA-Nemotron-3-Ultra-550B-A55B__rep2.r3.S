.section .rodata
.align 32
const_0_2:
    .double 0.2, 0.2, 0.2, 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function

.macro compute_row src_base dest_base
    // %r8 = src_row = src_base + i * stride
    mov \src_base, %r8
    mov %rbx, %rax
    imul %r12, %rax
    add %rax, %r8

    // %r11 = dest_row - src_row (for indexed store)
    mov \dest_base, %r11
    mov %rbx, %rax
    imul %r12, %rax
    add %rax, %r11
    sub %r8, %r11

    // %r15 = src_col_ptr = src_row + 8 (j=1)
    lea 8(%r8), %r15

    // %r9 = up_col_ptr = src_col_ptr - stride
    mov %r15, %r9
    sub %r12, %r9

    // %r10 = down_col_ptr = src_col_ptr + stride
    mov %r15, %r10
    add %r12, %r10

    // Vectorized loop: process 4 columns per iteration while col_ptr <= vec_end_ptr
    // vec_end_ptr = src_row + (n-5)*8
    mov %r13, %rax
    sub $5, %rax
    imul $8, %rax
    add %r8, %rax        // %rax = vec_end_ptr

    // While loop: check at top
    cmp %r15, %rax
    jg 2f                // if col_ptr > vec_end_ptr, skip vector loop

1:  // vector loop body
    vmovupd (%r9), %ymm1      // up
    vmovupd (%r10), %ymm2     // down
    vmovupd -8(%r15), %ymm3   // left
    vmovupd (%r15), %ymm4     // center
    vmovupd 8(%r15), %ymm5    // right

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1

    vmulpd %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%r11, %r15)  // store to dest

    add $32, %r15
    add $32, %r9
    add $32, %r10
    cmp %r15, %rax
    jle 1b                 // continue while col_ptr <= vec_end_ptr

2:  // Scalar loop for remainder columns
    // scalar_end_ptr = src_row + (n-2)*8
    mov %r13, %rax
    sub $2, %rax
    imul $8, %rax
    add %r8, %rax        // %rax = scalar_end_ptr

3:
    cmp %r15, %rax
    jg 4f                // if col_ptr > scalar_end_ptr, exit

    movsd (%r9), %xmm1        // up
    movsd (%r10), %xmm2       // down
    movsd -8(%r15), %xmm3     // left
    movsd (%r15), %xmm4       // center
    movsd 8(%r15), %xmm5      // right

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1

    mulsd %xmm0, %xmm1

    movsd %xmm1, (%r11, %r15)  // store to dest

    add $8, %r15
    add $8, %r9
    add $8, %r10
    jmp 3b

4:
.endm

jacobi2d:
    // Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    // %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    mov %rsi, %r13          // n
    lea (,%rsi,8), %r12     // stride = n*8
    mov %rdi, %r14          // tsteps
    mov %r13, %rbp
    sub $2, %rbp            // %rbp = n-2 (number of interior rows)

    // Load constant 0.2 into %ymm0 (and %xmm0)
    vmovapd const_0_2(%rip), %ymm0

.Ltsteps_loop:
    // First pass: compute all B rows from A
    mov $1, %rbx            // i = 1
.Li_loop_B:
    compute_row %rdx, %rcx  // src=A, dest=B
    inc %rbx
    cmp %rbp, %rbx
    jle .Li_loop_B

    // Second pass: compute all A rows from B
    mov $1, %rbx            // i = 1
.Li_loop_A:
    compute_row %rcx, %rdx  // src=B, dest=A
    inc %rbx
    cmp %rbp, %rbx
    jle .Li_loop_A

    dec %r14
    jnz .Ltsteps_loop

    // Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size jacobi2d, .-jacobi2d
