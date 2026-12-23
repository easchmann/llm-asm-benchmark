    .section .rodata
.LC0:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    // Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Move arguments to callee-saved
    movq %rdi, %r12   // tsteps
    movq %rsi, %r13   // n
    movq %rdx, %r14   // A
    movq %rcx, %r15   // B

    // Load constant 0.2 into ymm15 (and xmm15)
    leaq .LC0(%rip), %rax
    vbroadcastsd (%rax), %ymm15

    // Compute n-2 (interior rows/columns) -> %r10
    leaq -2(%r13), %r10

    // Outer loop over tsteps
.Ltsteps_loop:

    // ============ Pass 1: B = 0.2 * (A + A_left + A_right + A_up + A_down) ============
    movl $1, %ebx   // i = 1
.Li_loop_B:
    cmpq %r10, %rbx
    jg .Li_loop_B_end

    // Compute row pointers
    movq %rbx, %rax
    imulq %r13, %rax          // rax = i*n
    leaq (%r14,%rax,8), %rdi  // rdi = A_row_i
    leaq (%r15,%rax,8), %rsi  // rsi = B_row_i

    movq %rbx, %rax
    subq $1, %rax
    imulq %r13, %rax
    leaq (%r14,%rax,8), %r8   // r8 = A_row_im1

    movq %rbx, %rax
    addq $1, %rax
    imulq %r13, %rax
    leaq (%r14,%rax,8), %r9   // r9 = A_row_ip1

    // Inner loop over j
    movl $1, %r11            // j = 1
    leaq -5(%r13), %rcx      // vector_end = n-5
    cmpq %r11, %rcx
    jl .Lscalar_loop_B

.Lvector_loop_B:
    // Load 4 doubles from each needed row segment
    vmovupd (%rdi,%r11,8), %ymm0   // A[i][j..j+3]       (center)
    vmovupd -8(%rdi,%r11,8), %ymm1 // A[i][j-1..j+2]     (left)
    vmovupd 8(%rdi,%r11,8), %ymm2  // A[i][j+1..j+4]     (right)
    vmovupd (%r8,%r11,8), %ymm3    // A[i-1][j..j+3]     (up)
    vmovupd (%r9,%r11,8), %ymm4    // A[i+1][j..j+3]     (down)

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%r11,8)   // B[i][j..j+3]

    addq $4, %r11
    cmpq %r11, %rcx
    jge .Lvector_loop_B

.Lscalar_loop_B:
    cmpq %r10, %r11
    jg .Lscalar_loop_B_end
.Lscalar_loop_B_inner:
    // Scalar computation for one point
    vmovsd (%rdi,%r11,8), %xmm0    // A[i][j]
    vmovsd -8(%rdi,%r11,8), %xmm1  // A[i][j-1]
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 8(%rdi,%r11,8), %xmm2   // A[i][j+1]
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd (%r8,%r11,8), %xmm3     // A[i-1][j]
    vaddsd %xmm3, %xmm0, %xmm0
    vmovsd (%r9,%r11,8), %xmm4     // A[i+1][j]
    vaddsd %xmm4, %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0    // *0.2
    vmovsd %xmm0, (%rsi,%r11,8)    // B[i][j]

    incq %r11
    cmpq %r10, %r11
    jle .Lscalar_loop_B_inner
.Lscalar_loop_B_end:

    incq %rbx
    jmp .Li_loop_B
.Li_loop_B_end:

    // ============ Pass 2: A = 0.2 * (B + B_left + B_right + B_up + B_down) ============
    movl $1, %ebx   // i = 1
.Li_loop_A:
    cmpq %r10, %rbx
    jg .Li_loop_A_end

    // Row pointers (source B, destination A)
    movq %rbx, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %rdi   // rdi = B_row_i (source)
    leaq (%r14,%rax,8), %rsi   // rsi = A_row_i (dest)

    movq %rbx, %rax
    subq $1, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r8    // r8 = B_row_im1

    movq %rbx, %rax
    addq $1, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r9    // r9 = B_row_ip1

    // Inner loop over j
    movl $1, %r11
    leaq -5(%r13), %rcx
    cmpq %r11, %rcx
    jl .Lscalar_loop_A

.Lvector_loop_A:
    vmovupd (%rdi,%r11,8), %ymm0   // B[i][j..j+3]
    vmovupd -8(%rdi,%r11,8), %ymm1 // B[i][j-1..j+2]
    vmovupd 8(%rdi,%r11,8), %ymm2  // B[i][j+1..j+4]
    vmovupd (%r8,%r11,8), %ymm3    // B[i-1][j..j+3]
    vmovupd (%r9,%r11,8), %ymm4    // B[i+1][j..j+3]

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%r11,8)   // A[i][j..j+3]

    addq $4, %r11
    cmpq %r11, %rcx
    jge .Lvector_loop_A

.Lscalar_loop_A:
    cmpq %r10, %r11
    jg .Lscalar_loop_A_end
.Lscalar_loop_A_inner:
    vmovsd (%rdi,%r11,8), %xmm0    // B[i][j]
    vmovsd -8(%rdi,%r11,8), %xmm1  // B[i][j-1]
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 8(%rdi,%r11,8), %xmm2   // B[i][j+1]
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd (%r8,%r11,8), %xmm3     // B[i-1][j]
    vaddsd %xmm3, %xmm0, %xmm0
    vmovsd (%r9,%r11,8), %xmm4     // B[i+1][j]
    vaddsd %xmm4, %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi,%r11,8)    // A[i][j]

    incq %r11
    cmpq %r10, %r11
    jle .Lscalar_loop_A_inner
.Lscalar_loop_A_end:

    incq %rbx
    jmp .Li_loop_A
.Li_loop_A_end:

    // Decrement tsteps counter
    decq %r12
    jne .Ltsteps_loop

    // Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size jacobi2d, .-jacobi2d
