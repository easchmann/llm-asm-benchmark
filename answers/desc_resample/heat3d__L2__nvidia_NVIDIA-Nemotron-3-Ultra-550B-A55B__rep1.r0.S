.section .text
.globl heat3d
.type heat3d, @function
.align 16

// Macro for one stencil update from src (rdi) to dst (rsi)
// Uses registers:
//   r12 = n, r9 = stride_i, r10 = stride_j
//   r13 = tsteps (not modified), r14 = A_base, r15 = B_base (not modified)
//   rbx, rbp, rdx, r8, rcx, rax, r11 as temporaries
//   ymm0 = 0.25, ymm1 = 0.125
.macro UPDATE_KERNEL
    // i loop: i from 1 to n-2
    movq    %r9, %rdx           // i_offset = stride_i (i=1)
    movq    $1, %rbx            // i = 1
1\@:                              // i_loop
    leaq    2(%rbx), %r11
    cmpq    %r12, %r11
    jge     9\@f                // i_done

    // j loop: j from 1 to n-2
    movq    %r10, %r8           // j_offset = stride_j (j=1)
    movq    $1, %rbp            // j = 1
2\@:                              // j_loop
    leaq    2(%rbp), %r11
    cmpq    %r12, %r11
    jge     8\@f                // j_done

    // center_base = src + i_offset + j_offset
    leaq    (%rdi, %rdx), %rax
    addq    %r8, %rax

    // k loop: k from 1 to n-2
    movq    $1, %rcx            // k = 1
3\@:                              // vector_loop
    leaq    5(%rcx), %r11
    cmpq    %r12, %r11
    jge     4\@f                // scalar_loop

    // Vector body (4 doubles)
    vmovupd (%rax, %rcx, 8), %ymm2          // center
    vmovupd -8(%rax, %rcx, 8), %ymm3        // left
    vmovupd 8(%rax, %rcx, 8), %ymm4         // right

    // jminus
    movq    %rax, %r11
    subq    %r10, %r11
    vmovupd (%r11, %rcx, 8), %ymm5
    // jplus
    addq    %r10, %r11
    addq    %r10, %r11
    vmovupd (%r11, %rcx, 8), %ymm6

    // iminus
    movq    %rax, %r11
    subq    %r9, %r11
    vmovupd (%r11, %rcx, 8), %ymm7
    // iplus
    addq    %r9, %r11
    addq    %r9, %r11
    vmovupd (%r11, %rcx, 8), %ymm8

    // sum = left+right + jminus+jplus + iminus+iplus
    vaddpd  %ymm3, %ymm4, %ymm9
    vaddpd  %ymm5, %ymm6, %ymm10
    vaddpd  %ymm7, %ymm8, %ymm11
    vaddpd  %ymm9, %ymm10, %ymm9
    vaddpd  %ymm9, %ymm11, %ymm9

    // dst = 0.25*center + 0.125*sum
    vmulpd  %ymm0, %ymm2, %ymm10
    vmulpd  %ymm1, %ymm9, %ymm9
    vaddpd  %ymm10, %ymm9, %ymm9

    // store
    leaq    (%rsi, %rdx), %r11
    addq    %r8, %r11
    vmovupd %ymm9, (%r11, %rcx, 8)

    addq    $4, %rcx
    jmp     3\@b

4\@:                              // scalar_loop
    leaq    2(%rcx), %r11
    cmpq    %r12, %r11
    jge     5\@f                // k_done

    // Scalar body (1 double)
    leaq    (%rdi, %rdx), %r11
    addq    %r8, %r11
    leaq    (%r11, %rcx, 8), %r11
    movsd   (%r11), %xmm2               // center
    movsd   -8(%r11), %xmm3             // left
    movsd   8(%r11), %xmm4              // right

    // jminus
    movq    %r11, %rax
    subq    %r10, %rax
    movsd   (%rax), %xmm5
    // jplus
    addq    %r10, %rax
    addq    %r10, %rax
    movsd   (%rax), %xmm6

    // iminus
    movq    %r11, %rax
    subq    %r9, %rax
    movsd   (%rax), %xmm7
    // iplus
    addq    %r9, %rax
    addq    %r9, %rax
    movsd   (%rax), %xmm8

    // sum = left+right + jminus+jplus + iminus+iplus
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm7, %xmm8
    addsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm8                // xmm8 = sum

    // dst = 0.25*center + 0.125*sum
    mulsd   %xmm0, %xmm2                // 0.25*center
    mulsd   %xmm1, %xmm8                // 0.125*sum
    addsd   %xmm2, %xmm8                // result in xmm8

    // store
    leaq    (%rsi, %rdx), %r11
    addq    %r8, %r11
    leaq    (%r11, %rcx, 8), %r11
    movsd   %xmm8, (%r11)

    incq    %rcx
    jmp     4\@b

5\@:                              // k_done
    // next j
    addq    %r10, %r8
    incq    %rbp
    jmp     2\@b

8\@:                              // j_done
    // next i
    addq    %r9, %rdx
    incq    %rbx
    jmp     1\@b

9\@:                              // i_done
.endm


heat3d:
    // Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rdi, %r13            // tsteps
    movq    %rsi, %r12            // n
    movq    %rdx, %r14            // A_base
    movq    %rcx, %r15            // B_base

    // Compute strides
    movq    %r12, %r11
    imulq   %r12, %r11            // r11 = n*n
    movq    %r11, %r9
    shlq    $3, %r9               // r9 = stride_i = n*n*8
    movq    %r12, %r10
    shlq    $3, %r10              // r10 = stride_j = n*8

    // Constants 0.25 and 0.125 in ymm0, ymm1
    vmovq   $0x3fd0000000000000, %xmm0   // 0.25
    vbroadcastsd %xmm0, %ymm0
    vmovq   $0x3fc0000000000000, %xmm1   // 0.125
    vbroadcastsd %xmm1, %ymm1

    // tsteps loop
1:  // tstep_loop
    // First update: A -> B
    movq    %r14, %rdi            // src = A
    movq    %r15, %rsi            // dst = B
    UPDATE_KERNEL

    // Second update: B -> A
    movq    %r15, %rdi            // src = B
    movq    %r14, %rsi            // dst = A
    UPDATE_KERNEL

    decq    %r13
    jnz     1b

    // Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
