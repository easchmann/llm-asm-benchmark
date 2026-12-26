#include <linux/unistd.h>

.section .rodata
.align 32
.LC0:
    .quad 0x3fc0000000000000, 0x3fc0000000000000, 0x3fc0000000000000, 0x3fc0000000000000  // 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    // Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    // Allocate stack space for vector_limit_index (8 bytes) + padding for 32-byte alignment
    subq    $16, %rsp

    // Arguments: RDI=tsteps, RSI=n, RDX=A, RCX=B
    movq    %rdi, %r15            // r15 = tsteps
    shlq    $1, %r15              // r15 = 2 * tsteps (total single steps)
    movq    %rsi, %r14            // r14 = n
    movq    %rdx, %rbp            // rbp = base_A (will be reused)
    movq    %rcx, %r10            // r10 = base_B (will be reused)
    movq    %rbp, %r11            // r11 = src_base (initially A)
    movq    %r10, %r9             // r9  = dst_base (initially B)

    // Compute n^2
    movq    %r14, %rax
    imulq   %r14, %rax            // rax = n * n
    movq    %rax, %r13            // r13 = n^2 (temporarily)

    // Compute plane_stride_bytes = n^2 * 8
    leaq    (%rax,%rax,4), %r12   // r12 = n^2 * 5? No. leaq (rax, rax, 4) = rax + 4*rax = 5*rax.
    // Better: leaq (%rax,%rax,4) is 5*rax. We need 8*rax.
    leaq    (,%rax,8), %r12       // r12 = n^2 * 8

    // Compute row_stride_bytes = n * 8
    leaq    (,%r14,8), %rbx       // rbx = n * 8

    // Compute limit = n - 2 (interior count per dimension)
    movq    %r14, %r13
    subq    $2, %r13              // r13 = n - 2 (limit index)

    // Compute vector_limit_index = limit - 3 = n - 5
    movq    %r13, %rax
    subq    $3, %rax              // rax = n - 5
    movq    %rax, (%rsp)          // store vector_limit_index on stack

    // Load constant 0.125 into ymm8
    vmovapd .LC0(%rip), %ymm8

    // Main step loop (2 * tsteps iterations)
.step_loop:
    // i loop (1 to n-2)
    movq    $1, %rcx              // i = 1
.i_loop:
    cmpq    %r13, %rcx
    jg      .i_loop_end           // if i > limit, exit i loop

    // j loop (1 to n-2)
    movq    $1, %rdx              // j = 1
.j_loop:
    cmpq    %r13, %rdx
    jg      .j_loop_end           // if j > limit, exit j loop

    // Compute row offset = i * plane_stride + j * row_stride
    movq    %rcx, %rax
    imulq   %r12, %rax            // rax = i * plane_stride_bytes
    movq    %rdx, %rsi
    imulq   %rbx, %rsi            // rsi = j * row_stride_bytes
    addq    %rsi, %rax            // rax = offset for (i,j)

    // Base pointers for current row in src and dst
    leaq    (%r11,%rax), %rsi     // rsi = src_row (center)
    leaq    (%r9,%rax), %rdi      // rdi = dst_row

    // Neighbor row pointers (relative to src_row)
    leaq    -%r12(%rsi), %rbp     // rbp = src_im1_row (i-1)
    leaq    %r12(%rsi), %r10      // r10 = src_ip1_row (i+1)
    leaq    -%rbx(%rsi), %r8      // r8  = src_jm1_row (j-1)
    leaq    %rbx(%rsi), %r14      // r14 = src_jp1_row (j+1)

    // k loop (vectorized + scalar)
    movq    $1, %rax              // k = 1 (index)

.vector_loop:
    // Check vector loop limit (signed comparison works for negative limits)
    cmpq    (%rsp), %rax
    jg      .scalar_loop          // if k > vector_limit_index, go to scalar

    // Load 4 doubles (AVX) for center and 6 neighbors
    vmovupd (%rsi,%rax,8), %ymm0          // center: k, k+1, k+2, k+3
    vmovupd (%rbp,%rax,8), %ymm1          // i-1
    vmovupd (%r10,%rax,8), %ymm2          // i+1
    vmovupd (%r8,%rax,8), %ymm3           // j-1
    vmovupd (%r14,%rax,8), %ymm4          // j+1
    vmovupd -8(%rsi,%rax,8), %ymm5        // k-1: k-1, k, k+1, k+2
    vmovupd 8(%rsi,%rax,8), %ymm6         // k+1: k+1, k+2, k+3, k+4

    // Compute: 2*center + sum(neighbors)
    vmovapd %ymm0, %ymm7
    vaddpd  %ymm0, %ymm7, %ymm7           // 2*center
    vaddpd  %ymm1, %ymm7, %ymm7           // + i-1
    vaddpd  %ymm2, %ymm7, %ymm7           // + i+1
    vaddpd  %ymm3, %ymm7, %ymm7           // + j-1
    vaddpd  %ymm4, %ymm7, %ymm7           // + j+1
    vaddpd  %ymm5, %ymm7, %ymm7           // + k-1
    vaddpd  %ymm6, %ymm7, %ymm7           // + k+1

    // Multiply by 0.125
    vmulpd  %ymm8, %ymm7, %ymm7

    // Store result
    vmovupd %ymm7, (%rdi,%rax,8)

    // Next k (step 4)
    addq    $4, %rax
    jmp     .vector_loop

.scalar_loop:
    // Scalar cleanup for remaining k (1 to 3 elements)
    cmpq    %r13, %rax
    jg      .k_loop_end           // if k > limit, exit k loop

    // Load scalar doubles
    vmovsd  (%rsi,%rax,8), %xmm0          // center
    vmovsd  (%rbp,%rax,8), %xmm1          // i-1
    vmovsd  (%r10,%rax,8), %xmm2          // i+1
    vmovsd  (%r8,%rax,8), %xmm3           // j-1
    vmovsd  (%r14,%rax,8), %xmm4          // j+1
    vmovsd  -8(%rsi,%rax,8), %xmm5        // k-1
    vmovsd  8(%rsi,%rax,8), %xmm6         // k+1

    // Compute: 2*center + sum(neighbors)
    vmovapd %xmm0, %xmm7
    vaddsd  %xmm0, %xmm7, %xmm7           // 2*center
    vaddsd  %xmm1, %xmm7, %xmm7
    vaddsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vaddsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7

    // Multiply by 0.125 (low 64 bits of ymm8)
    vmulsd  %xmm8, %xmm7, %xmm7

    // Store result
    vmovsd  %xmm7, (%rdi,%rax,8)

    incq    %rax
    jmp     .scalar_loop

.k_loop_end:
    // Next j
    incq    %rdx
    jmp     .j_loop

.j_loop_end:
    // Next i
    incq    %rcx
    jmp     .i_loop

.i_loop_end:
    // Swap src and dst pointers for next step
    xchgq   %r11, %r9

    // Decrement step counter
    decq    %r15
    jnz     .step_loop

    // Epilogue
    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
