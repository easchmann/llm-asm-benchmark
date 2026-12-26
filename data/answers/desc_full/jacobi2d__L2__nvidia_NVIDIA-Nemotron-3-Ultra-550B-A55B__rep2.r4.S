.section .rodata
.align 32
const_0_2:
    .double 0.2, 0.2, 0.2, 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function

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

    // Load constant 0.2 into %ymm0 (broadcast to all 4 lanes)
    vmovapd const_0_2(%rip), %ymm0

.Ltsteps_loop:
    // First pass: compute all B rows from A (src=%rdx, dest=%rcx)
    mov $1, %rbx            // i = 1
.Li_loop_B:
    // Compute row i of B from A
    // src_row = A + i*stride
    mov %rdx, %r8
    mov %rbx, %rax
    imul %r12, %rax
    add %rax, %r8           // %r8 = src_row

    // dest_row = B + i*stride, offset = dest_row - src_row
    mov %rcx, %r11
    mov %rbx, %rax
    imul %r12, %rax
    add %rax, %r11
    sub %r8, %r11           // %r11 = dest_row - src_row

    // col_ptr = src_row + 8 (j=1)
    lea 8(%r8), %r15

    // up_col_ptr = col_ptr - stride
    mov %r15, %r9
    sub %r12, %r9

    // down_col_ptr = col_ptr + stride
    mov %r15, %r10
    add %r12, %r10

    // Vectorized loop: process 4 columns per iteration while col_ptr <= vec_end_ptr
    // vec_end_ptr = src_row + (n-5)*8
    mov %r13, %rax
    sub $5, %rax
    imul $8, %rax
    add %r8, %rax           // %rax = vec_end_ptr

    cmp %r15, %rax
    jg .Lvec_done_B%=       // if col_ptr > vec_end_ptr, skip vector loop

.Lvec_loop_B%=:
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
    jle .Lvec_loop_B%=

.Lvec_done_B%=:
    // Scalar loop for remainder columns
    // scalar_end_ptr = src_row + (n-2)*8
    mov %r13, %rax
    sub $2, %rax
    imul $8, %rax
    add %r8, %rax           // %rax = scalar_end_ptr

.Lscalar_loop_B%=:
    cmp %r15, %rax
    jg .Lscalar_done_B%=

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
    jmp .Lscalar_loop_B%=

.Lscalar_done_B%=:
    inc %rbx
    cmp %rbp, %rbx
    jle .Li_loop_B

    // Second pass: compute all A rows from B (src=%rcx, dest=%rdx)
    mov $1, %rbx            // i = 1
.Li_loop_A:
    // Compute row i of A from B
    mov %rcx, %r8
    mov %rbx, %rax
    imul %r12, %rax
    add %rax, %r8           // %r8 = src_row

    mov %rdx, %r11
    mov %rbx, %rax
    imul %r12, %rax
    add %rax, %r11
    sub %r8, %r11           // %r11 = dest_row - src_row

    lea 8(%r8), %r15

    mov %r15, %r9
    sub %r12, %r9

    mov %r15, %r10
    add %r12, %r10

    mov %r13, %rax
    sub $5, %rax
    imul $8, %rax
    add %r8, %rax

    cmp %r15, %rax
    jg .Lvec_done_A%=

.Lvec_loop_A%=:
    vmovupd (%r9), %ymm1
    vmovupd (%r10), %ymm2
    vmovupd -8(%r15), %ymm3
    vmovupd (%r15), %ymm4
    vmovupd 8(%r15), %ymm5

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1

    vmulpd %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%r11, %r15)

    add $32, %r15
    add $32, %r9
    add $32, %r10
    cmp %r15, %rax
    jle .Lvec_loop_A%=

.Lvec_done_A%=:
    mov %r13, %rax
    sub $2, %rax
    imul $8, %rax
    add %r8, %rax

.Lscalar_loop_A%=:
    cmp %r15, %rax
    jg .Lscalar_done_A%=

    movsd (%r9), %xmm1
    movsd (%r10), %xmm2
    movsd -8(%r15), %xmm3
    movsd (%r15), %xmm4
    movsd 8(%r15), %xmm5

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1

    mulsd %xmm0, %xmm1

    movsd %xmm1, (%r11, %r15)

    add $8, %r15
    add $8, %r9
    add $8, %r10
    jmp .Lscalar_loop_A%=

.Lscalar_done_A%=:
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
