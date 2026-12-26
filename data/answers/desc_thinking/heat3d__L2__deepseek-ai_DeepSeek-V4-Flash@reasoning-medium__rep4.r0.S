    .text
    .globl heat3d
    .type heat3d, @function

// Macro to perform one stencil update:
//   dst = 0.25*src + 0.125*(neighbors of src)
// src and dst are registers containing base pointers to the arrays.
.macro UPDATE src, dst
    // i loop: i = 1 .. n-2
    movq $1, %rax
.Li_\@:
    cmpq %rbx, %rax
    jg .Li_done_\@

    // j loop: j = 1 .. n-2
    movq $1, %rcx
.Lj_\@:
    cmpq %rbx, %rcx
    jg .Lj_done_\@

    // compute offset = i*(n*n*8) + j*(n*8) + 8
    movq %rax, %rbp
    imulq %r9, %rbp         // rbp = i * n2_bytes
    movq %rcx, %rdx
    imulq %r8, %rdx         // rdx = j * n_bytes
    addq %rdx, %rbp
    addq $8, %rbp           // +8 for k=1

    // set source and destination pointers
    movq \src, %rdi
    addq %rbp, %rdi
    movq \dst, %rsi
    addq %rbp, %rsi

    // inner k loop: k = 1 .. n-2
    movq %rbx, %rdx
.Lk_\@:
    movsd (%rdi), %xmm0     // c = A[i][j][k]
    movsd -8(%rdi), %xmm1   // left  = A[i][j][k-1]
    movsd 8(%rdi), %xmm2    // right = A[i][j][k+1]
    movsd (%rdi,%r10), %xmm3 // down  = A[i][j-1][k]   (r10 = -n_bytes)
    movsd (%rdi,%r8), %xmm4  // up    = A[i][j+1][k]   (r8  = n_bytes)
    movsd (%rdi,%r11), %xmm5 // back  = A[i-1][j][k]   (r11 = -n2_bytes)
    movsd (%rdi,%r9), %xmm6  // front = A[i+1][j][k]   (r9  = n2_bytes)

    // result = 0.25*c + 0.125*(neighbors sum)
    mulsd %xmm9, %xmm0      // 0.25*c
    movsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm5, %xmm7
    addsd %xmm6, %xmm7
    mulsd %xmm8, %xmm7      // 0.125 * neighbors_sum
    addsd %xmm7, %xmm0      // result
    movsd %xmm0, (%rsi)

    // advance to next k
    addq $8, %rdi
    addq $8, %rsi
    decq %rdx
    jnz .Lk_\@

    incq %rcx
    jmp .Lj_\@
.Lj_done_\@:
    incq %rax
    jmp .Li_\@
.Li_done_\@:
.endm

heat3d:
    // Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Move arguments to callee-saved registers
    movq %rdi, %r15     // tsteps
    movq %rsi, %r14     // n
    movq %rdx, %r13     // A
    movq %rcx, %r12     // B

    // Compute n-2
    movq %r14, %rax
    subq $2, %rax
    movq %rax, %rbx

    // Compute n_bytes = n * 8
    movq %r14, %r8
    shlq $3, %r8

    // Compute n2_bytes = n * n * 8
    movq %r14, %rax
    imulq %r14, %rax
    shlq $3, %rax
    movq %rax, %r9

    // Compute -n_bytes and -n2_bytes
    movq %r8, %r10
    negq %r10
    movq %r9, %r11
    negq %r11

    // Load constants 0.125 and 0.25
    movsd .Lconst_125(%rip), %xmm8
    movsd .Lconst_25(%rip), %xmm9

    // tsteps loop
    jmp .Ltstep_test
.Ltstep_loop:
    // B = update(A)
    UPDATE %r13, %r12
    // A = update(B)
    UPDATE %r12, %r13
    decq %r15
.Ltstep_test:
    cmpq $0, %r15
    jg .Ltstep_loop

    // Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
.Lconst_125:
    .double 0.125
.Lconst_25:
    .double 0.25
