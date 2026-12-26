.section .text
.globl heat3d
.type heat3d, @function

/* Macro to perform one pass: compute dst from src.
 * Registers used (must be set before call):
 *   r12 = n
 *   r13 = n*8
 *   r14 = n*n*8
 *   r8  = n-2
 *   r11 = n-5
 *   ymm0 = 0.125 (broadcast)
 *   ymm1 = 0.25  (broadcast)
 *   \src = base pointer of source array (rdx or rcx)
 *   \dst = base pointer of destination array (rcx or rdx)
 * Clobbers: rax, rbx, rbp, rsi, rdi, r9, r15, ymm3-ymm10, xmm3-xmm9
 */
.macro do_pass src dst
    lea rsi, [\src + r14]       // src_i for i=1
    lea rdi, [\dst + r14]       // dst_i for i=1
    mov r15, 1                  // i = 1
i_loop\@:
    cmp r15, r8
    jg i_loop_end\@
    mov rbp, 1                  // j = 1
    lea r9, [rsi + r13]         // src_ij for j=1
    lea rbx, [rdi + r13]        // dst_ij for j=1
j_loop\@:
    cmp rbp, r8
    jg j_loop_end\@
    mov rax, 1                  // k = 1 (element index)
k_vector_loop\@:
    cmp rax, r11                // r11 = n-5
    jg k_vector_loop_end\@
    vmovupd ymm4, [r9 + rax*8 - 8]      // left  (k-1)
    vmovupd ymm3, [r9 + rax*8]          // center
    vmovupd ymm5, [r9 + rax*8 + 8]      // right (k+1)
    vmovupd ymm6, [r9 - r13 + rax*8]    // up    (j-1)
    vmovupd ymm7, [r9 + r13 + rax*8]    // down  (j+1)
    vmovupd ymm8, [r9 - r14 + rax*8]    // front (i-1)
    vmovupd ymm9, [r9 + r14 + rax*8]    // back  (i+1)
    vaddpd ymm10, ymm4, ymm5
    vaddpd ymm10, ymm10, ymm6
    vaddpd ymm10, ymm10, ymm7
    vaddpd ymm10, ymm10, ymm8
    vaddpd ymm10, ymm10, ymm9           // sum of 6 neighbors
    vmulpd ymm3, ymm3, ymm1             // center * 0.25
    vmulpd ymm10, ymm10, ymm0           // sum * 0.125
    vaddpd ymm3, ymm3, ymm10            // result
    vmovupd [rbx + rax*8], ymm3         // store
    add rax, 4
    jmp k_vector_loop\@
k_vector_loop_end\@:
k_scalar_loop\@:
    cmp rax, r8
    jg k_loop_end\@
    vmovsd xmm3, [r9 + rax*8]
    vmovsd xmm4, [r9 + rax*8 - 8]
    vmovsd xmm5, [r9 + rax*8 + 8]
    vmovsd xmm6, [r9 - r13 + rax*8]
    vmovsd xmm7, [r9 + r13 + rax*8]
    vmovsd xmm8, [r9 - r14 + rax*8]
    vmovsd xmm9, [r9 + r14 + rax*8]
    vaddsd xmm4, xmm4, xmm5
    vaddsd xmm4, xmm4, xmm6
    vaddsd xmm4, xmm4, xmm7
    vaddsd xmm4, xmm4, xmm8
    vaddsd xmm4, xmm4, xmm9
    vmulsd xmm4, xmm4, xmm0
    vmulsd xmm3, xmm3, xmm1
    vaddsd xmm3, xmm3, xmm4
    vmovsd [rbx + rax*8], xmm3
    inc rax
    jmp k_scalar_loop\@
k_loop_end\@:
    add rbp, 1
    add r9, r13
    add rbx, r13
    jmp j_loop\@
j_loop_end\@:
    add r15, 1
    add rsi, r14
    add rdi, r14
    jmp i_loop\@
i_loop_end\@:
.endm

heat3d:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    mov r10, rdi                // tsteps
    mov r12, rsi                // n
    // rdx = A, rcx = B

    lea r13, [r12*8]            // n*8
    imul r14, r12, r13          // n*n*8
    mov r8, r12
    sub r8, 2                   // n-2
    mov r11, r12
    sub r11, 5                  // n-5

    vmovsd xmm0, [rel c_0_125]
    vbroadcastsd ymm0, xmm0     // ymm0 = 0.125
    vmovsd xmm1, [rel c_0_25]
    vbroadcastsd ymm1, xmm1     // ymm1 = 0.25

    test r10, r10
    jz .Lend

.Ltstep_loop:
    do_pass rdx, rcx            // B from A
    do_pass rcx, rdx            // A from B
    dec r10
    jnz .Ltstep_loop

.Lend:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

.section .rodata
.align 8
c_0_125: .double 0.125
c_0_25:  .double 0.25
