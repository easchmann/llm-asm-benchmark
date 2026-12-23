/*
 * bicg - BiCG kernel implementation
 * Computes s = A^T * r and q = A * p
 *
 * x86-64 assembly with AVX2 vectorization
 * GNU assembler, AT&T syntax, System V AMD64 ABI
 */

#include <stddef.h>

.section .text
.balign 32
.globl bicg
.type bicg, @function

bicg:
    /* 
     * Arguments (System V AMD64 ABI):
     * RDI = m (columns)
     * RSI = n (rows)
     * RDX = A (matrix, n x m, row-major)
     * RCX = s (output vector, length m)
     * R8  = q (output vector, length n)
     * R9  = p (input vector, length m)
     * [RSP+8] = r (input vector, length n)
     */
    
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    /* Load arguments into callee-saved registers */
    movq    %rdi, %r14        /* m */
    movq    %rsi, %r15        /* n */
    movq    %rdx, %r12        /* A */
    movq    %rcx, %r13        /* s */
    movq    %r8,  %rbx        /* q */
    
    /* Load r from stack */
    movq    48(%rsp), %rdi    /* r (56 bytes = 6*8 for saved regs + 8 for return addr) */
    
    /* r9 = p (already in r9) */
    movq    %r9, %rbp         /* p */
    
    /* ============================================================
     * Compute q = A * p  (q has length n, A is n x m)
     * ============================================================ */
    
    /* Initialize q to zero */
    xorl    %eax, %eax
    testq   %r15, %r15        /* n */
    jle     .Lq_done
    
    vxorps  %ymm0, %ymm0, %ymm0
    movq    %r15, %rcx
    shrq    $3, %rcx          /* n/4 vectors of 4 doubles */
    testq   %rcx, %rcx
    je      .Lq_scalar_init
    
.Lq_vec_init:
    vmovupd %ymm0, (%rbx)
    vmovupd %ymm0, 32(%rbx)
    addq    $64, %rbx
    decq    %rcx
    jne     .Lq_vec_init
    
    /* Handle remainder */
    movq    %r15, %rcx
    andq    $3, %rcx          /* n % 4 */
    jz      .Lq_done
    subq    %rcx, %rbx        /* Adjust rbx back */
    
.Lq_scalar_init:
    vxorpd  %xmm0, %xmm0, %xmm0
.Lq_scalar_loop:
    vmovsd  %xmm0, (%rbx)
    addq    $8, %rbx
    decq    %rcx
    jne     .Lq_scalar_loop
    jmp     .Lq_done
    
.Lq_done:
    /* Restore q pointer */
    movq    %r8, %rbx
    
    /* ============================================================
     * Main computation: loop over rows i = 0..n-1
     *   q[i] = sum_j A[i,j] * p[j]
     *   s[j] += A[i,j] * r[i]  (for all j)
     * ============================================================ */
    
    /* Initialize s to zero */
    vxorps  %ymm0, %ymm0, %ymm0
    movq    %r14, %rcx        /* m */
    shrq    $4, %rcx          /* m/4 vectors of 4 doubles */
    movq    %r13, %rdi        /* s pointer */
    testq   %rcx, %rcx
    je      .Ls_scalar_init
    
.Ls_vec_init:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rcx
    jne     .Ls_vec_init
    
    movq    %r14, %rcx
    andq    $3, %rcx          /* m % 4 */
    jz      .Ls_init_done
    subq    %rcx, %rdi
    
.Ls_scalar_init:
    vxorpd  %xmm0, %xmm0, %xmm0
.Ls_scalar_loop:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jne     .Ls_scalar_loop
    
.Ls_init_done:
    
    /* Main row loop */
    movq    %r15, %rdi        /* n rows */
    testq   %rdi, %rdi
    jle     .Lrow_done
    
    /* Row pointers */
    movq    %r12, %rsi        /* A row pointer */
    movq    %rbp, %r8         /* p pointer (base) */
    movq    %rdi, %rcx        /* r pointer */
    movq    %rbx, %r9         /* q pointer */
    movq    %r13, %r10        /* s pointer */
    
.Lrow_loop:
    /* Load r[i] */
    vmovsd  (%rcx), %xmm1
    vbroadcastsd %xmm1, %ymm1     /* Broadcast r[i] to all lanes */
    
    /* Compute q[i] = dot(A[i,:], p) and accumulate s += A[i,:] * r[i] */
    movq    %r14, %rax        /* m columns */
    movq    %rsi, %rdx        /* A row start */
    movq    %r8,  %r11        /* p start */
    movq    %r10, %r11        /* s start (reuse r11) */
    
    /* Vectorized loop: process 4 doubles at a time */
    movq    %rax, %r11
    shrq    $2, %r11          /* m/4 */
    testq   %r11, %r11
    je      .Lscalar_row
    
    vxorpd  %ymm2, %ymm2, %ymm2    /* Accumulator for q[i] */
    
.Lvec_row:
    /* Load 4 elements from A row */
    vmovupd (%rdx), %ymm3
    
    /* Load 4 elements from p */
    vmovupd (%r8), %ymm4
    
    /* Multiply A * p for q accumulation */
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    
    /* Multiply A * r[i] for s accumulation */
    vmulpd  %ymm3, %ymm1, %ymm5
    
    /* Load current s, add, store */
    vmovupd (%r10), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r10)
    
    /* Advance pointers */
    addq    $32, %rdx         /* A + 4 doubles */
    addq    $32, %r8          /* p + 4 doubles */
    addq    $32, %r10         /* s + 4 doubles */
    
    decq    %r11
    jne     .Lvec_row
    
    /* Horizontal sum of ymm2 for q[i] */
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vmovsd  %xmm2, (%r9)      /* Store q[i] */
    jmp     .Lnext_row
    
.Lscalar_row:
    /* Scalar remainder for q[i] */
    vxorpd  %xmm2, %xmm2, %xmm2
    movq    %rax, %r11
    andq    $3, %r11          /* m % 4 */
    jz      .Lstore_q
    
.Lscalar_q_loop:
    vmovsd  (%rdx), %xmm3     /* A[i,j] */
    vmovsd  (%r8), %xmm4      /* p[j] */
    vmulsd  %xmm3, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    
    /* s[j] += A[i,j] * r[i] */
    vmulsd  %xmm3, %xmm1, %xmm5
    vmovsd  (%r10), %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r10)
    
    addq    $8, %rdx
    addq    $8, %r8
    addq    $8, %r10
    decq    %r11
    jne     .Lscalar_q_loop
    
.Lstore_q:
    vmovsd  %xmm2, (%r9)
    
.Lnext_row:
    /* Advance to next row */
    addq    $8, %rcx          /* r + 1 */
    addq    $8, %r9           /* q + 1 */
    
    /* Reset column pointers for next row */
    movq    %r14, %rax
    leaq    (%rsi,%rax,8), %rsi   /* A += m*8 (next row) */
    movq    %rbp, %r8         /* p reset */
    movq    %r13, %r10        /* s reset */
    
    decq    %rdi
    jne     .Lrow_loop
    
.Lrow_done:
    
    /* ============================================================
     * Restore registers and return
     * ============================================================ */
    vzeroupper
    
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    retq

.size bicg, .-bicg
