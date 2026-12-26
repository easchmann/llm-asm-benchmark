.section .text
.global heat3d
.type heat3d, @function

/* 
 * void heat3d(long tsteps, long n, double *A, double *B)
 * 
 * Performs tsteps steps of a 3D heat equation stencil on interior points
 * of two n x n x n arrays A and B (last index fastest). Each step consists
 * of two sub-steps: B = A + 0.125*(D_i A + D_j A + D_k A) and then the same
 * update from B back into A. Boundary elements are never modified.
 * 
 * Uses AVX2 for vectorization over the k dimension (4 doubles per iteration).
 * Handles arbitrary n >= 3 at runtime.
 */

.macro STENCIL_KERNEL
    /* 
     * Register usage in kernel:
     *   rsi = base_src (current source array)
     *   rdi = base_dst (current destination array)
     *   r14 = n
     *   r11 = stride_j (bytes per j row = n*8)
     *   rbp = stride_i (bytes per i plane = n*n*8)
     *   rbx = src_i (pointer to current i-plane in src)
     *   r8  = i counter (n-2 down to 1)
     *   r9  = j counter (n-2 down to 1)
     *   rdx = src_ij (pointer to current j-row in src)
     *   rcx = dst_ij (pointer to current j-row in dst)
     *   r10 = src_k (pointer to current k-chunk in src)
     *   rax = dst_k (pointer to current k-chunk in dst)
     *   ymm0 = 0.25 (broadcast)
     *   ymm1 = 0.125 (broadcast)
     *   [rsp]     = vec_end_ptr (end pointer for vector loop)
     *   [rsp + 8] = k_end_ptr   (end pointer for scalar loop)
     */
    mov r8, r14
    sub r8, 2                   // i_counter = n-2
    lea rbx, [rsi + rbp]        // src_i for i=1
.i_loop\@:
    lea rdx, [rbx + r11]        // src_ij for j=1
    mov rcx, rdx
    sub rcx, rsi
    add rcx, rdi                // dst_ij = src_ij - base_src + base_dst
    mov r9, r14
    sub r9, 2                   // j_counter = n-2
.j_loop\@:
    mov r10, rdx                // src_k = src_ij
    mov rax, rcx                // dst_k = dst_ij
    /* k_end_ptr = src_ij + (n-2)*8 = src_ij + stride_j - 16 */
    lea r10, [rdx + r11 - 16]
    mov [rsp + 8], r10
    mov r10, rdx
    /* Vector loop only if n >= 6 */
    cmp r14, 6
    jl .vector_done\@
    /* vec_end_ptr = src_ij + (n-5)*8 = src_ij + stride_j - 40 */
    lea r10, [rdx + r11 - 40]
    mov [rsp], r10
    mov r10, rdx
.vector_loop\@:
    cmp r10, [rsp]
    jg .vector_done\@
    /* Load center and six neighbors */
    vmovupd ymm2, [r10]            // center
    vmovupd ymm3, [r10 - 8]        // left (k-1)
    vmovupd ymm4, [r10 + 8]        // right (k+1)
    vmovupd ymm5, [r10 - r11]      // up (j-1)
    vmovupd ymm6, [r10 + r11]      // down (j+1)
    vmovupd ymm7, [r10 - rbp]      // front (i-1)
    vmovupd ymm8, [r10 + rbp]      // back (i+1)
    /* sum = left+right+up+down+front+back */
    vaddpd ymm9, ymm3, ymm4
    vaddpd ymm9, ymm9, ymm5
    vaddpd ymm9, ymm9, ymm6
    vaddpd ymm9, ymm9, ymm7
    vaddpd ymm9, ymm9, ymm8
    /* result = 0.25*center + 0.125*sum */
    vmulpd ymm10, ymm2, ymm0
    vmulpd ymm9, ymm9, ymm1
    vaddpd ymm10, ymm10, ymm9
    vmovupd [rax], ymm10
    add r10, 32
    add rax, 32
    jmp .vector_loop\@
.vector_done\@:
    /* Scalar remainder loop */
.scalar_loop\@:
    cmp r10, [rsp + 8]
    jge .scalar_done\@
    vmovsd xmm2, [r10]
    vmovsd xmm3, [r10 - 8]
    vmovsd xmm4, [r10 + 8]
    vmovsd xmm5, [r10 - r11]
    vmovsd xmm6, [r10 + r11]
    vmovsd xmm7, [r10 - rbp]
    vmovsd xmm8, [r10 + rbp]
    vaddsd xmm9, xmm3, xmm4
    vaddsd xmm9, xmm9, xmm5
    vaddsd xmm9, xmm9, xmm6
    vaddsd xmm9, xmm9, xmm7
    vaddsd xmm9, xmm9, xmm8
    vmulsd xmm10, xmm2, xmm0
    vmulsd xmm9, xmm9, xmm1
    vaddsd xmm10, xmm10, xmm9
    vmovsd [rax], xmm10
    add r10, 8
    add rax, 8
    jmp .scalar_loop\@
.scalar_done\@:
    add rdx, r11                // next j: src_ij += stride_j
    mov rcx, rdx
    sub rcx, rsi
    add rcx, rdi                // dst_ij = src_ij - base_src + base_dst
    dec r9
    jnz .j_loop\@
    add rbx, rbp                // next i: src_i += stride_i
    dec r8
    jnz .i_loop\@
.endm

heat3d:
    /* Save callee-saved registers */
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    /* Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    mov r15, rdi                // tsteps
    mov r14, rsi                // n
    mov r12, rdx                // original A
    mov r13, rcx                // original B

    /* Compute strides: stride_i = n*n*8, stride_j = n*8 */
    mov rax, r14
    mul r14                     // rax = n*n (assumes no overflow)
    lea rbp, [rax*8]            // stride_i
    lea r11, [r14*8]            // stride_j

    /* Load constants 0.25 and 0.125 into ymm0, ymm1 */
    vbroadcastsd ymm0, [rel c_0_25]
    vbroadcastsd ymm1, [rel c_0_125]

    /* Allocate stack space for vec_end_ptr and k_end_ptr */
    sub rsp, 16

.outer_tsteps:
    /* First sub-step: src = A, dst = B */
    mov rsi, r12
    mov rdi, r13
    STENCIL_KERNEL

    /* Second sub-step: src = B, dst = A */
    mov rsi, r13
    mov rdi, r12
    STENCIL_KERNEL

    dec r15
    jnz .outer_tsteps

    /* Clean up stack */
    add rsp, 16

    /* Restore callee-saved registers */
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

.section .rodata
.align 16
c_0_25:
    .double 0.25
c_0_125:
    .double 0.125

.size heat3d, .-heat3d
