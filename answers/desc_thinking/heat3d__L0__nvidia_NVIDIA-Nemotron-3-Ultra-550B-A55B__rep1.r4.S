.section .text
.globl heat3d
.type heat3d, @function

/* Macro to perform the k-loop for a single row (j fixed).
 * Inputs:
 *   %r9  = src_ij (base pointer for current j row in src)
 *   %r10 = dst_ij (base pointer for current j row in dst)
 *   %r13 = n*8
 *   %r14 = n*n*8
 *   %r15 = n-2
 *   %ymm0 = 0.125
 *   %ymm1 = 0.25
 * Clobbers: %rax, %r8, %r11, %r12, %ymm3-%ymm10
 */
.macro k_loop
    mov $1, %rax                  // k = 1
    mov %r15, %r11
    sub $7, %r11                  // limit for 8-element vector loop (n-9)
    jle 1f\@                      // skip if n < 10

    // Precompute up_base and down_base for this row
    mov %r9, %r8
    sub %r13, %r8                 // %r8 = up_base
    mov %r9, %r12
    add %r13, %r12                // %r12 = down_base

    // 8-element vector loop (two 256-bit vectors = 8 doubles)
    .p2align 4
1\@:  cmp %r11, %rax
    jg 2f\@

    // Prefetch next cache lines (for next iteration)
    prefetcht0 64(%r9, %rax, 8)
    prefetcht0 64(%r8, %rax, 8)
    prefetcht0 64(%r12, %rax, 8)

    // First vector (k .. k+3)
    vmovupd -8(%r9, %rax, 8), %ymm3   // left
    vmovupd (%r9, %rax, 8), %ymm4     // center
    vmovupd 8(%r9, %rax, 8), %ymm5    // right
    vmovupd (%r8, %rax, 8), %ymm6     // up
    vmovupd (%r12, %rax, 8), %ymm7    // down
    // front
    mov %r9, %r11
    sub %r14, %r11
    vmovupd (%r11, %rax, 8), %ymm8
    // back
    mov %r9, %r11
    add %r14, %r11
    vmovupd (%r11, %rax, 8), %ymm9

    vaddpd %ymm5, %ymm3, %ymm10
    vaddpd %ymm6, %ymm10, %ymm10
    vaddpd %ymm7, %ymm10, %ymm10
    vaddpd %ymm8, %ymm10, %ymm10
    vaddpd %ymm9, %ymm10, %ymm10
    vmulpd %ymm1, %ymm4, %ymm4
    vmulpd %ymm0, %ymm10, %ymm10
    vaddpd %ymm10, %ymm4, %ymm4
    vmovupd %ymm4, (%r10, %rax, 8)

    // Second vector (k+4 .. k+7)
    vmovupd 24(%r9, %rax, 8), %ymm3   // left
    vmovupd 32(%r9, %rax, 8), %ymm4   // center
    vmovupd 40(%r9, %rax, 8), %ymm5   // right
    vmovupd 32(%r8, %rax, 8), %ymm6   // up
    vmovupd 32(%r12, %rax, 8), %ymm7  // down
    // front
    mov %r9, %r11
    sub %r14, %r11
    vmovupd 32(%r11, %rax, 8), %ymm8
    // back
    mov %r9, %r11
    add %r14, %r11
    vmovupd 32(%r11, %rax, 8), %ymm9

    vaddpd %ymm5, %ymm3, %ymm10
    vaddpd %ymm6, %ymm10, %ymm10
    vaddpd %ymm7, %ymm10, %ymm10
    vaddpd %ymm8, %ymm10, %ymm10
    vaddpd %ymm9, %ymm10, %ymm10
    vmulpd %ymm1, %ymm4, %ymm4
    vmulpd %ymm0, %ymm10, %ymm10
    vaddpd %ymm10, %ymm4, %ymm4
    vmovupd %ymm4, 32(%r10, %rax, 8)

    add $8, %rax
    jmp 1b\@

2\@:  // 4-element vector loop for remainder
    mov %r15, %r11
    sub $3, %r11                  // limit for 4-element loop (n-5)
    jle 3f\@

    .p2align 4
3\@:  cmp %r11, %rax
    jg 4f\@

    vmovupd -8(%r9, %rax, 8), %ymm3
    vmovupd (%r9, %rax, 8), %ymm4
    vmovupd 8(%r9, %rax, 8), %ymm5
    vmovupd (%r8, %rax, 8), %ymm6
    vmovupd (%r12, %rax, 8), %ymm7
    mov %r9, %r11
    sub %r14, %r11
    vmovupd (%r11, %rax, 8), %ymm8
    mov %r9, %r11
    add %r14, %r11
    vmovupd (%r11, %rax, 8), %ymm9

    vaddpd %ymm5, %ymm3, %ymm10
    vaddpd %ymm6, %ymm10, %ymm10
    vaddpd %ymm7, %ymm10, %ymm10
    vaddpd %ymm8, %ymm10, %ymm10
    vaddpd %ymm9, %ymm10, %ymm10
    vmulpd %ymm1, %ymm4, %ymm4
    vmulpd %ymm0, %ymm10, %ymm10
    vaddpd %ymm10, %ymm4, %ymm4
    vmovupd %ymm4, (%r10, %rax, 8)

    add $4, %rax
    jmp 3b\@

4\@:  // Scalar loop for final 1-3 elements
    cmp %r15, %rax
    jg 5f\@

    .p2align 4
5\@:  cmp %r15, %rax
    jg 6f\@

    vmovsd -8(%r9, %rax, 8), %xmm3
    vmovsd (%r9, %rax, 8), %xmm4
    vmovsd 8(%r9, %rax, 8), %xmm5
    vmovsd (%r8, %rax, 8), %xmm6
    vmovsd (%r12, %rax, 8), %xmm7
    mov %r9, %r11
    sub %r14, %r11
    vmovsd (%r11, %rax, 8), %xmm8
    mov %r9, %r11
    add %r14, %r11
    vmovsd (%r11, %rax, 8), %xmm9

    vaddsd %xmm5, %xmm3, %xmm3
    vaddsd %xmm6, %xmm3, %xmm3
    vaddsd %xmm7, %xmm3, %xmm3
    vaddsd %xmm8, %xmm3, %xmm3
    vaddsd %xmm9, %xmm3, %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmulsd %xmm1, %xmm4, %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%r10, %rax, 8)

    inc %rax
    jmp 5b\@

6\@:
.endm


/* Macro to perform one full pass: compute dst from src.
 * Registers used (set before invocation):
 *   %rsi = src array base pointer
 *   %rdi = dst array base pointer
 *   %r12 = n
 *   %r13 = n*8
 *   %r14 = n*n*8
 *   %r15 = n-2
 *   %ymm0 = 0.125
 *   %ymm1 = 0.25
 * Clobbers: %rax, %rbx, %rbp, %r8, %r9, %r10, %r11, %r12, %rsi, %rdi,
 *           %ymm3-%ymm10, %xmm3-%xmm9
 * Preserves: %r13, %r14, %r15, %ymm0, %ymm1
 */
.macro do_pass
    // Set up src_i and dst_i for i=1 (offset by one plane)
    lea (%r14, %rsi), %rsi        // src_i = src + n*n*8
    lea (%r14, %rdi), %rdi        // dst_i = dst + n*n*8
    mov $1, %rbp                  // i = 1

i_loop\@:
    cmp %r15, %rbp
    jg i_end\@

    // Process pairs of j rows
    mov %r15, %r12                // %r12 = n-2
    shr $1, %r12                  // number of pairs
    test %r12, %r12
    jz j_cleanup\@

    mov $1, %rbx                  // j = 1
j_pair_loop\@:
    // Row j
    mov %rsi, %r9
    add %r13, %r9                 // src_ij = src_i + n*8
    mov %rdi, %r10
    add %r13, %r10                // dst_ij = dst_i + n*8
    k_loop

    // Row j+1
    add %r13, %r9
    add %r13, %r10
    k_loop

    add $2, %rbx
    dec %r12
    jnz j_pair_loop\@

j_cleanup\@:
    // If (n-2) is odd, process the last row
    bt $0, %r15
    jnc i_next\@

    mov %rsi, %r9
    add %r13, %r9
    mov %rdi, %r10
    add %r13, %r10
    k_loop

i_next\@:
    add $1, %rbp
    add %r14, %rsi
    add %r14, %rdi
    jmp i_loop\@

i_end\@:
.endm


heat3d:
    // Callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    // Stack slot for tsteps (8 bytes)
    sub $8, %rsp

    // Arguments: %rdi=tsteps, %rsi=n, %rdx=A, %rcx=B
    mov %rdi, (%rsp)              // store tsteps on stack
    mov %rsi, %r12                // %r12 = n

    // Precompute constants
    lea (,%r12,8), %r13           // %r13 = n*8
    mov %r12, %r14
    imul %r13, %r14               // %r14 = n*n*8
    mov %r12, %r15
    sub $2, %r15                  // %r15 = n-2

    // Load 0.125 and 0.25 into vector registers
    vmovsd .LC0(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0     // %ymm0 = 0.125
    vmovsd .LC1(%rip), %xmm1
    vbroadcastsd %xmm1, %ymm1     // %ymm1 = 0.25

    // Time-step loop
    mov (%rsp), %r10              // load tsteps into %r10
    test %r10, %r10
    jz .Lend

.Ltstep_loop:
    // Pass 1: B from A (src=A in %rdx, dst=B in %rcx)
    // Save tsteps because do_pass clobbers %r10
    push %r10
    mov %rdx, %rsi
    mov %rcx, %rdi
    do_pass
    pop %r10

    // Pass 2: A from B (src=B in %rcx, dst=A in %rdx)
    push %r10
    mov %rcx, %rsi
    mov %rdx, %rdi
    do_pass
    pop %r10

    dec %r10
    mov %r10, (%rsp)              // store updated tsteps
    jnz .Ltstep_loop

.Lend:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.section .rodata
.align 8
.LC0: .double 0.125
.LC1: .double 0.25
