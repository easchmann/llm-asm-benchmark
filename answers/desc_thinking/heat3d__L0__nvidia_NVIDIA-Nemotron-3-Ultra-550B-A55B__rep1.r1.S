.section .text
.globl heat3d
.type heat3d, @function

/* Macro to perform one pass: compute dst from src.
 * Registers used (must be set before call):
 *   %r12 = n
 *   %r13 = n*8
 *   %r14 = n*n*8
 *   %r8  = n-2
 *   %r11 = n-5
 *   %ymm0 = 0.125 (broadcast)
 *   %ymm1 = 0.25  (broadcast)
 *   \src = base pointer of source array (%rdx or %rcx)
 *   \dst = base pointer of destination array (%rcx or %rdx)
 * Clobbers: %rax, %rbx, %rbp, %rsi, %rdi, %r9, %r10, %r12, %r15,
 *           %ymm3-%ymm10, %xmm3-%xmm9
 */
.macro do_pass src dst
    lea (%r14, \src), %rsi        // src_i for i=1
    lea (%r14, \dst), %rdi        // dst_i for i=1
    mov $1, %r15                  // i = 1
i_loop\@:
    cmp %r8, %r15
    jg i_loop_end\@
    mov $1, %rbp                  // j = 1
    lea (%r13, %rsi), %r9         // src_ij for j=1
    lea (%r13, %rdi), %rbx        // dst_ij for j=1
j_loop\@:
    cmp %r8, %rbp
    jg j_loop_end\@
    // Set up neighbor bases
    mov %r9, %r10
    sub %r13, %r10                // up_base = src_ij - stride
    mov %r9, %rdx
    add %r13, %rdx                // down_base = src_ij + stride
    mov %r9, %rcx
    sub %r14, %rcx                // front_base = src_ij - plane_stride
    mov %r9, %r12
    add %r14, %r12                // back_base = src_ij + plane_stride
    mov $1, %rax                  // k = 1
k_vector_loop\@:
    cmp %r11, %rax
    jg k_vector_loop_end\@
    vmovupd -8(%r9, %rax, 8), %ymm4   // left  (k-1)
    vmovupd (%r9, %rax, 8), %ymm3     // center
    vmovupd 8(%r9, %rax, 8), %ymm5    // right (k+1)
    vmovupd (%r10, %rax, 8), %ymm6    // up    (j-1)
    vmovupd (%rdx, %rax, 8), %ymm7    // down  (j+1)
    vmovupd (%rcx, %rax, 8), %ymm8    // front (i-1)
    vmovupd (%r12, %rax, 8), %ymm9    // back  (i+1)
    vaddpd %ymm5, %ymm4, %ymm10       // left + right
    vaddpd %ymm6, %ymm10, %ymm10      // + up
    vaddpd %ymm7, %ymm10, %ymm10      // + down
    vaddpd %ymm8, %ymm10, %ymm10      // + front
    vaddpd %ymm9, %ymm10, %ymm10      // + back
    vmulpd %ymm1, %ymm3, %ymm3        // center * 0.25
    vmulpd %ymm0, %ymm10, %ymm10      // sum * 0.125
    vaddpd %ymm10, %ymm3, %ymm3       // result
    vmovupd %ymm3, (%rbx, %rax, 8)    // store
    add $4, %rax
    jmp k_vector_loop\@
k_vector_loop_end\@:
k_scalar_loop\@:
    cmp %r8, %rax
    jg k_loop_end\@
    vmovsd -8(%r9, %rax, 8), %xmm4
    vmovsd (%r9, %rax, 8), %xmm3
    vmovsd 8(%r9, %rax, 8), %xmm5
    vmovsd (%r10, %rax, 8), %xmm6
    vmovsd (%rdx, %rax, 8), %xmm7
    vmovsd (%rcx, %rax, 8), %xmm8
    vmovsd (%r12, %rax, 8), %xmm9
    vaddsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm6, %xmm4, %xmm4
    vaddsd %xmm7, %xmm4, %xmm4
    vaddsd %xmm8, %xmm4, %xmm4
    vaddsd %xmm9, %xmm4, %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%rbx, %rax, 8)
    inc %rax
    jmp k_scalar_loop\@
k_loop_end\@:
    add $1, %rbp
    add %r13, %r9
    add %r13, %rbx
    jmp j_loop\@
j_loop_end\@:
    add $1, %r15
    add %r14, %rsi
    add %r14, %rdi
    jmp i_loop\@
i_loop_end\@:
.endm

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r10                // tsteps
    mov %rsi, %r12                // n
    // %rdx = A, %rcx = B

    lea (,%r12,8), %r13           // r13 = n*8
    mov %r12, %r14
    imul %r13, %r14               // r14 = n*n*8
    mov %r12, %r8
    sub $2, %r8                   // r8 = n-2
    mov %r12, %r11
    sub $5, %r11                  // r11 = n-5

    vmovsd .LC0(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0     // ymm0 = 0.125
    vmovsd .LC1(%rip), %xmm1
    vbroadcastsd %xmm1, %ymm1     // ymm1 = 0.25

    test %r10, %r10
    jz .Lend

.Ltstep_loop:
    push %r10
    push %rdx
    push %rcx
    do_pass %rdx, %rcx            // B from A
    pop %rcx
    pop %rdx
    do_pass %rcx, %rdx            // A from B
    pop %r10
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
