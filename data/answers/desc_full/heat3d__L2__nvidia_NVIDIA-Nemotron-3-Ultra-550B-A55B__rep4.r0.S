.section .rodata
.align 32
CONST_6:
    .double 6.0
CONST_0_125:
    .double 0.125

.section .text
.globl heat3d
.type heat3d, @function

.macro UPDATE src dst
    // Compute n-2, vector count, remainder count
    mov     r8, rbx              // r8 = n
    sub     r8, 2                // r8 = n-2 (i_cnt)
    mov     r10, r8
    shr     r10, 2               // r10 = vec_cnt = (n-2)/4
    mov     rax, r8
    and     rax, 3
    mov     QWORD PTR [rsp+48], rax   // store rem_cnt

    // Initialize row_start pointers on stack
    // ROW_CURR = src + stride_i + stride_j
    lea     rax, [\src + r12 + rbp]
    mov     QWORD PTR [rsp+0], rax
    // ROW_IM1 = src + stride_j
    lea     rax, [\src + rbp]
    mov     QWORD PTR [rsp+8], rax
    // ROW_IP1 = src + 2*stride_i + stride_j
    lea     rax, [\src + r12*2 + rbp]
    mov     QWORD PTR [rsp+16], rax
    // ROW_JM1 = src + stride_i
    lea     rax, [\src + r12]
    mov     QWORD PTR [rsp+24], rax
    // ROW_JP1 = src + stride_i + 2*stride_j
    lea     rax, [\src + r12 + rbp*2]
    mov     QWORD PTR [rsp+32], rax
    // ROW_DST = dst + stride_i + stride_j
    lea     rax, [\dst + r12 + rbp]
    mov     QWORD PTR [rsp+40], rax

.L_i_loop_\@:
    // Load row_start into current pointers
    mov     rax, QWORD PTR [rsp+0]    // ptr_curr
    mov     rcx, QWORD PTR [rsp+8]    // ptr_im1
    mov     rdx, QWORD PTR [rsp+16]   // ptr_ip1
    mov     rsi, QWORD PTR [rsp+24]   // ptr_jm1
    mov     rdi, QWORD PTR [rsp+32]   // ptr_jp1
    mov     r11, QWORD PTR [rsp+40]   // ptr_dst

    mov     r9, r8                    // j_cnt = i_cnt (n-2)

.L_j_loop_\@:
    // Vector loop
    test    r10, r10
    jz      .L_scalar_loop_\@

.L_vec_loop_\@:
    vmovupd ymm0, [rax]           // center
    vmovupd ymm1, [rax - 8]       // center_m1
    vmovupd ymm2, [rax + 8]       // center_p1
    vmovupd ymm3, [rcx]           // im1
    vmovupd ymm4, [rdx]           // ip1
    vmovupd ymm5, [rsi]           // jm1
    vmovupd ymm6, [rdi]           // jp1

    vaddpd  ymm7, ymm3, ymm4      // im1 + ip1
    vaddpd  ymm7, ymm7, ymm5      // + jm1
    vaddpd  ymm7, ymm7, ymm6      // + jp1
    vaddpd  ymm7, ymm7, ymm1      // + center_m1
    vaddpd  ymm7, ymm7, ymm2      // + center_p1

    vmulpd  ymm10, ymm0, ymm8     // 6 * center
    vsubpd  ymm7, ymm7, ymm10     // sum - 6*center
    vmulpd  ymm7, ymm7, ymm9      // * 0.125
    vaddpd  ymm7, ymm7, ymm0      // + center

    vmovupd [r11], ymm7           // store result

    add     rax, 32
    add     rcx, 32
    add     rdx, 32
    add     rsi, 32
    add     rdi, 32
    add     r11, 32

    dec     r10
    jnz     .L_vec_loop_\@

.L_scalar_loop_\@:
    mov     r10, QWORD PTR [rsp+48]   // rem_cnt
    test    r10, r10
    jz      .L_j_loop_end_\@

.L_scalar_body_\@:
    vmovsd  xmm0, [rax]           // center
    vmovsd  xmm1, [rax - 8]       // center_m1
    vmovsd  xmm2, [rax + 8]       // center_p1
    vmovsd  xmm3, [rcx]           // im1
    vmovsd  xmm4, [rdx]           // ip1
    vmovsd  xmm5, [rsi]           // jm1
    vmovsd  xmm6, [rdi]           // jp1

    vaddsd  xmm7, xmm3, xmm4
    vaddsd  xmm7, xmm7, xmm5
    vaddsd  xmm7, xmm7, xmm6
    vaddsd  xmm7, xmm7, xmm1
    vaddsd  xmm7, xmm7, xmm2

    vmulsd  xmm10, xmm0, xmm8     // 6 * center
    vsubsd  xmm7, xmm7, xmm10
    vmulsd  xmm7, xmm7, xmm9      // * 0.125
    vaddsd  xmm7, xmm7, xmm0

    vmovsd  [r11], xmm7

    add     rax, 8
    add     rcx, 8
    add     rdx, 8
    add     rsi, 8
    add     rdi, 8
    add     r11, 8

    dec     r10
    jnz     .L_scalar_body_\@

.L_j_loop_end_\@:
    // Advance current pointers by stride_j for next j
    add     rax, rbp
    add     rcx, rbp
    add     rdx, rbp
    add     rsi, rbp
    add     rdi, rbp
    add     r11, rbp

    dec     r9
    jnz     .L_j_loop_\@

    // Update row_start pointers by adding stride_i for next i
    add     QWORD PTR [rsp+0], r12
    add     QWORD PTR [rsp+8], r12
    add     QWORD PTR [rsp+16], r12
    add     QWORD PTR [rsp+24], r12
    add     QWORD PTR [rsp+32], r12
    add     QWORD PTR [rsp+40], r12

    dec     r8
    jnz     .L_i_loop_\@
.endm

heat3d:
    // Prologue: save callee-saved registers
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15

    // Allocate stack space for row_start pointers (6*8=48) + rem_cnt (8) = 56 bytes
    sub     rsp, 56

    // Save arguments
    mov     rbx, rsi        // n
    mov     r13, rdi        // tsteps
    mov     r14, rdx        // A
    mov     r15, rcx        // B

    // Compute strides
    mov     rbp, rbx        // stride_j = n
    imul    r12, rbx, rbx   // stride_i = n*n

    // Load constants into YMM and XMM registers
    vbroadcastsd ymm8, [CONST_6]
    vbroadcastsd ymm9, [CONST_0_125]
    vmovsd      xmm8, [CONST_6]
    vmovsd      xmm9, [CONST_0_125]

.L_tsteps_loop:
    // Step 1: A -> B
    UPDATE  r14, r15
    // Step 2: B -> A
    UPDATE  r15, r14

    dec     r13
    jnz     .L_tsteps_loop

    // Epilogue
    add     rsp, 56
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    vzeroupper
    ret

.size heat3d, .-heat3d
