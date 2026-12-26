.section .rodata
.align 16
const_0_2:
    .quad 0x3FC999999999999A   // 0.2 in IEEE 754 double precision

.section .text
.align 16
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    // Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Register assignment:
    // RDI: tsteps -> RBX (outer loop counter)
    // RSI: n -> RBP (constant)
    // RDX: A -> R12 (base pointer)
    // RCX: B -> R13 (base pointer)
    movq    %rdi, %rbx            // tsteps
    movq    %rsi, %rbp            // n
    movq    %rdx, %r12            // A base
    movq    %rcx, %r13            // B base

    // Compute row_stride = n * 8 bytes -> R14
    leaq    (,%rbp,8), %r14       // row_stride = n * 8

    // Compute n_minus_2 = n - 2
    // vec_count = (n-2) / 4, rem_count = (n-2) % 4
    movq    %rbp, %rax
    subq    $2, %rax              // rax = n - 2
    movq    %rax, %r10
    shrq    $2, %r10              // vec_count = (n-2) >> 2
    andq    $3, %rax              // rax = (n-2) & 3
    movq    %rax, %r11            // rem_count

    // Load constant 0.2 into YMM0 (broadcast)
    vmovsd  const_0_2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0     // YMM0 = [0.2, 0.2, 0.2, 0.2]

    // Outer loop over tsteps
    testq   %rbx, %rbx
    jle     .Lend                 // if tsteps <= 0, skip (though tsteps >= 1 per spec)

.Louter_loop:
    // ========== Phase 1: B from A ==========
    // src = A (R12), dst = B (R13)
    // i from 1 to n-2 inclusive
    movq    $1, %r15              // i = 1

.Li_loop_phase1:
    // Check if i < n-1 (i <= n-2)
    leaq    -1(%rbp), %rax        // rax = n-1
    cmpq    %rax, %r15
    jge     .Lphase1_done         // if i >= n-1, exit i-loop

    // Compute base pointers (byte addresses)
    // Use RDI as temporary for i * row_stride
    movq    %r15, %rdi
    imulq   %r14, %rdi            // rdi = i * row_stride
    leaq    8(%r12,%rdi), %rax    // rax = A[i] + 8 (center row)
    leaq    8(%r13,%rdi), %rsi    // rsi = B[i] + 8 (destination)
    movq    %rax, %rcx
    subq    %r14, %rcx            // rcx = A[i-1] + 8 (up row)
    movq    %rax, %rdx
    addq    %r14, %rdx            // rdx = A[i+1] + 8 (down row)

    // Initialize byte offset for this row
    xorq    %r8, %r8              // r8 = 0

    // Vector loop
    testq   %r10, %r10            // vec_count
    jz      .Lphase1_remainder    // if zero, skip to remainder

    movq    %r10, %r9             // r9 = vec_count (down-counter)

.Lvec_loop_phase1:
    // Load 4 doubles from center, left, right, up, down
    vmovupd (%rax,%r8), %ymm1     // center
    vmovupd -8(%rax,%r8), %ymm2   // left
    vmovupd 8(%rax,%r8), %ymm3    // right
    vmovupd (%rcx,%r8), %ymm4     // up
    vmovupd (%rdx,%r8), %ymm5     // down

    // Sum: center + left + right + up + down
    vaddpd  %ymm2, %ymm1, %ymm6   // ymm6 = center + left
    vaddpd  %ymm3, %ymm6, %ymm6   // + right
    vaddpd  %ymm4, %ymm6, %ymm6   // + up
    vaddpd  %ymm5, %ymm6, %ymm6   // + down

    // Multiply by 0.2
    vmulpd  %ymm0, %ymm6, %ymm6   // ymm6 *= 0.2

    // Store to B[i] + offset
    vmovupd %ymm6, (%rsi,%r8)

    // Next vector
    addq    $32, %r8              // offset += 32 bytes (4 doubles)
    decq    %r9
    jnz     .Lvec_loop_phase1

.Lphase1_remainder:
    testq   %r11, %r11            // rem_count
    jz      .Lphase1_row_done

    movq    %r11, %r9             // r9 = rem_count
    // r8 already holds current byte offset (multiple of 32)

.Lscalar_loop_phase1:
    // Load scalar doubles
    vmovsd  (%rax,%r8), %xmm1     // center
    vmovsd  -8(%rax,%r8), %xmm2   // left
    vaddsd  %xmm2, %xmm1, %xmm1   // center + left
    vmovsd  8(%rax,%r8), %xmm2    // right
    vaddsd  %xmm2, %xmm1, %xmm1   // + right
    vmovsd  (%rcx,%r8), %xmm2     // up
    vaddsd  %xmm2, %xmm1, %xmm1   // + up
    vmovsd  (%rdx,%r8), %xmm2     // down
    vaddsd  %xmm2, %xmm1, %xmm1   // + down

    // Multiply by 0.2 (low 64 bits of ymm0)
    vmulsd  %xmm0, %xmm1, %xmm1   // xmm1 *= 0.2

    // Store
    vmovsd  %xmm1, (%rsi,%r8)

    addq    $8, %r8
    decq    %r9
    jnz     .Lscalar_loop_phase1

.Lphase1_row_done:
    incq    %r15                  // i++
    jmp     .Li_loop_phase1       // next row

.Lphase1_done:
    // ========== Phase 2: A from B ==========
    // src = B (R13), dst = A (R12)
    movq    $1, %r15              // i = 1

.Li_loop_phase2:
    leaq    -1(%rbp), %rax        // rax = n-1
    cmpq    %rax, %r15
    jge     .Lphase2_done

    // Compute base pointers for B (src) and A (dst)
    movq    %r15, %rdi
    imulq   %r14, %rdi            // rdi = i * row_stride
    leaq    8(%r13,%rdi), %rax    // rax = B[i] + 8 (center row)
    leaq    8(%r12,%rdi), %rsi    // rsi = A[i] + 8 (destination)
    movq    %rax, %rcx
    subq    %r14, %rcx            // rcx = B[i-1] + 8 (up)
    movq    %rax, %rdx
    addq    %r14, %rdx            // rdx = B[i+1] + 8 (down)

    // Initialize byte offset for this row
    xorq    %r8, %r8              // r8 = 0

    // Vector loop
    testq   %r10, %r10
    jz      .Lphase2_remainder

    movq    %r10, %r9

.Lvec_loop_phase2:
    vmovupd (%rax,%r8), %ymm1     // center
    vmovupd -8(%rax,%r8), %ymm2   // left
    vmovupd 8(%rax,%r8), %ymm3    // right
    vmovupd (%rcx,%r8), %ymm4     // up
    vmovupd (%rdx,%r8), %ymm5     // down

    vaddpd  %ymm2, %ymm1, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6

    vmulpd  %ymm0, %ymm6, %ymm6

    vmovupd %ymm6, (%rsi,%r8)

    addq    $32, %r8
    decq    %r9
    jnz     .Lvec_loop_phase2

.Lphase2_remainder:
    testq   %r11, %r11
    jz      .Lphase2_row_done

    movq    %r11, %r9

.Lscalar_loop_phase2:
    vmovsd  (%rax,%r8), %xmm1
    vmovsd  -8(%rax,%r8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  8(%rax,%r8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%rcx,%r8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%rdx,%r8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    vmulsd  %xmm0, %xmm1, %xmm1

    vmovsd  %xmm1, (%rsi,%r8)

    addq    $8, %r8
    decq    %r9
    jnz     .Lscalar_loop_phase2

.Lphase2_row_done:
    incq    %r15
    jmp     .Li_loop_phase2

.Lphase2_done:
    // Decrement tsteps counter
    decq    %rbx
    jnz     .Louter_loop          // jump to outer loop if tsteps > 0

.Lend:
    // Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
