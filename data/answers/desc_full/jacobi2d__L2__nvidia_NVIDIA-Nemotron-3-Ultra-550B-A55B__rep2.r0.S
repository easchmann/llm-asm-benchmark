.section .rodata
.align 32
const_0_2:
    .double 0.2, 0.2, 0.2, 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function

.macro compute_row src_base dest_base
    // %r8 = row_i (src)
    mov \src_base, %r8
    mov %rbx, %rax
    imul %r12, %rax
    add %rax, %r8

    // %r9 = row_up, %r10 = row_down
    lea -%r12(%r8), %r9
    lea %r12(%r8), %r10

    // %r11 = dest_row
    mov \dest_base, %r11
    mov %rbx, %rax
    imul %r12, %rax
    add %rax, %r11

    // %r15 = ptr (current column pointer, starts at j=1)
    lea 8(%r8), %r15

    // %rax = end_ptr_vec = row_i + (n-5)*8
    mov %r13, %rax
    sub $5, %rax
    imul $8, %rax
    add %r8, %rax

    // Vectorized loop (4 doubles per iteration)
1:
    vmovupd -%r12(%r15), %ymm1      // up
    vmovupd %r12(%r15), %ymm2       // down
    vmovupd -8(%r15), %ymm3         // left
    vmovupd (%r15), %ymm4           // center
    vmovupd 8(%r15), %ymm5          // right

    vaddpd %ymm2, %ymm1, %ymm1      // up + down
    vaddpd %ymm3, %ymm1, %ymm1      // + left
    vaddpd %ymm4, %ymm1, %ymm1      // + center
    vaddpd %ymm5, %ymm1, %ymm1      // + right

    vmulpd %ymm0, %ymm1, %ymm1      // * 0.2

    vmovupd %ymm1, -%r8(%r11, %r15) // store to dest

    add $32, %r15
    cmp %rax, %r15
    jle 1b

    // Scalar loop for remainder columns
    // %rax = end_scalar = row_i + (n-2)*8
    mov %r13, %rax
    sub $2, %rax
    imul $8, %rax
    add %r8, %rax

2:
    cmp %rax, %r15
    jg 3f

    movsd -%r12(%r15), %xmm1        // up
    movsd %r12(%r15), %xmm2         // down
    movsd -8(%r15), %xmm3           // left
    movsd (%r15), %xmm4             // center
    movsd 8(%r15), %xmm5            // right

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1

    mulsd %xmm0, %xmm1

    movsd %xmm1, -%r8(%r11, %r15)   // store to dest

    add $8, %r15
    jmp 2b

3:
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

    // Load constant 0.2 into %ymm0
    vmovapd const_0_2(%rip), %ymm0

.Ltsteps_loop:
    mov $1, %rbx            // i = 1
.Li_loop:
    // B from A
    compute_row %rdx, %rcx
    // A from B
    compute_row %rcx, %rdx

    inc %rbx
    cmp %rbp, %rbx
    jle .Li_loop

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
