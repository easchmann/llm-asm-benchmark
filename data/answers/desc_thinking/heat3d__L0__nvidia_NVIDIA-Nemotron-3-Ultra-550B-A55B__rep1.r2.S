.section .text
.globl heat3d
.type heat3d, @function

/* Macro to perform one pass: compute dst from src.
 * Registers used (must be set before invocation):
 *   %rsi = src array base pointer
 *   %rdi = dst array base pointer
 *   %r12 = n
 *   %r13 = n*8
 *   %r14 = n*n*8
 *   %r15 = n-2
 *   %r11 = n-5
 *   %ymm0 = 0.125 (broadcast)
 *   %ymm1 = 0.25  (broadcast)
 * Clobbers: %rax, %rbx, %rbp, %r8, %r9, %r10, %rsi, %rdi,
 *           %ymm3-%ymm10, %xmm3-%xmm9
 * Preserves: %r11, %r12, %r13, %r14, %r15, %ymm0, %ymm1
 */
.macro do_pass
    // Set up src_i and dst_i for i=1 (offset by one plane)
    lea (%r14, %rsi), %rsi        // src_i = src + n*n*8
    lea (%r14, %rdi), %rdi        // dst_i = dst + n*n*8
    mov $1, %rbp                  // i = 1
i_loop\@:
    cmp %r15, %rbp
    jg i_end\@

    // Set up src_ij and dst_ij for j=1 (offset by one row)
    mov %rsi, %r9
    add %r13, %r9                 // src_ij = src_i + n*8
    mov %rdi, %r10
    add %r13, %r10                // dst_ij = dst_i + n*8
    mov $1, %rbx                  // j = 1
j_loop\@:
    cmp %r15, %rbx
    jg j_end\@

    mov $1, %rax                  // k = 1
k_vec_loop\@:
    cmp %r11, %rax
    jg k_vec_end\@

    // Load 4-element vectors for center, left, right
    vmovupd -8(%r9, %rax, 8), %ymm4   // left  (k-1)
    vmovupd (%r9, %rax, 8), %ymm3     // center
    vmovupd 8(%r9, %rax, 8), %ymm5    // right (k+1)

    // Load neighbors using %r8 as temporary base register
    mov %r9, %r8
    sub %r13, %r8
    vmovupd (%r8, %rax, 8), %ymm6     // up    (j-1)
    mov %r9, %r8
    add %r13, %r8
    vmovupd (%r8, %rax, 8), %ymm7     // down  (j+1)
    mov %r9, %r8
    sub %r14, %r8
    vmovupd (%r8, %rax, 8), %ymm8     // front (i-1)
    mov %r9, %r8
    add %r14, %r8
    vmovupd (%r8, %rax, 8), %ymm9     // back  (i+1)

    // Compute: 0.125*(sum of 6 neighbors) + 0.25*center
    vaddpd %ymm5, %ymm4, %ymm10
    vaddpd %ymm6, %ymm10, %ymm10
    vaddpd %ymm7, %ymm10, %ymm10
    vaddpd %ymm8, %ymm10, %ymm10
    vaddpd %ymm9, %ymm10, %ymm10
    vmulpd %ymm1, %ymm3, %ymm3        // center * 0.25
    vmulpd %ymm0, %ymm10, %ymm10      // sum * 0.125
    vaddpd %ymm10, %ymm3, %ymm3       // result
    vmovupd %ymm3, (%r10, %rax, 8)    // store

    add $4, %rax
    jmp k_vec_loop\@
k_vec_end\@:

k_scalar_loop\@:
    cmp %r15, %rax
    jg k_scalar_end\@

    vmovsd -8(%r9, %rax, 8), %xmm4
    vmovsd (%r9, %rax, 8), %xmm3
    vmovsd 8(%r9, %rax, 8), %xmm5

    mov %r9, %r8
    sub %r13, %r8
    vmovsd (%r8, %rax, 8), %xmm6
    mov %r9, %r8
    add %r13, %r8
    vmovsd (%r8, %rax, 8), %xmm7
    mov %r9, %r8
    sub %r14, %r8
    vmovsd (%r8, %rax, 8), %xmm8
    mov %r9, %r8
    add %r14, %r8
    vmovsd (%r8, %rax, 8), %xmm9

    vaddsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm6, %xmm4, %xmm4
    vaddsd %xmm7, %xmm4, %xmm4
    vaddsd %xmm8, %xmm4, %xmm4
    vaddsd %xmm9, %xmm4, %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r10, %rax, 8)

    inc %rax
    jmp k_scalar_loop\@
k_scalar_end\@:

    add $1, %rbx
    add %r13, %r9
    add %r13, %r10
    jmp j_loop\@
j_end\@:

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

    // Arguments: %rdi=tsteps, %rsi=n, %rdx=A, %rcx=B
    mov %rdi, %r10                // %r10 = tsteps
    mov %rsi, %r12                // %r12 = n

    // Precompute constants
    lea (,%r12,8), %r13           // %r13 = n*8
    mov %r12, %r14
    imul %r13, %r14               // %r14 = n*n*8
    mov %r12, %r15
    sub $2, %r15                  // %r15 = n-2
    mov %r15, %r11
    sub $3, %r11                  // %r11 = n-5

    // Load 0.125 and 0.25 into vector registers
    vmovsd .LC0(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0     // %ymm0 = 0.125
    vmovsd .LC1(%rip), %xmm1
    vbroadcastsd %xmm1, %ymm1     // %ymm1 = 0.25

    test %r10, %r10
    jz .Lend

.Ltstep_loop:
    // Pass 1: B from A (src=A in %rdx, dst=B in %rcx)
    mov %rdx, %rsi
    mov %rcx, %rdi
    do_pass

    // Pass 2: A from B (src=B in %rcx, dst=A in %rdx)
    mov %rcx, %rsi
    mov %rdx, %rdi
    do_pass

    dec %r10
    jnz .Ltstep_loop

.Lend:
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
