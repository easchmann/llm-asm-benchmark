#include <sys/errno.h>

.text
.balign 32
.globl gesummv
.type gesummv, @function
gesummv:
    # System V AMD64 calling convention:
    # rdi = n, rsi = alpha, rdx = beta, rcx = A, r8 = B, r9 = tmp
    # [rsp+8] = x, [rsp+16] = y
    # Registers: rbx, rbp, r12-r15 must be preserved.
    # We will use rbx for n, r12 for x, r13 for y.

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %rbp

    movq    %rdi, %rbx          # rbx = n
    movq    8(%rsp), %r12       # r12 = x (saved rbx)
    movq    16(%rsp), %r13      # r13 = y (saved rbp)
    
    movq    %rcx, %rdi          # rdi = A
    movq    %r8, %rsi           # rsi = B
    movq    %r9, %rdx           # rdx = tmp

    vmovsd  %xmm1, %xmm4        # xmm4 = alpha
    vmovsd  %xmm2, %xmm5        # xmm5 = beta
    vbroadcastsd %xmm4, %ymm4   # ymm4 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm5, %ymm5   # ymm5 = [beta, beta, beta, beta]

    xorq    %rax, %rax          # i = 0
    testq   %rbx, %rbx
    jle     .L_end_outer

.L_outer_loop:
    # Registers for inner loop:
    # rdi = A + i*n
    # rsi = B + i*n
    # rdx = tmp + i (for scalar store later)
    # r12 = x
    # ymm0 = sumA (4 doubles)
    # ymm1 = sumB (4 doubles)
    
    vxorpd  %ymm0, %ymm0, %ymm0 # sumA = 0
    vxorpd  %ymm1, %ymm1, %ymm1 # sumB = 0
    xorq    %rcx, %rcx          # j = 0
    
    movq    %rbx, %rbp          # p = n (copy for inner loop)
    subq    $3, %rbp
    jl      .L_scalar_inner     # if n < 4

.L_vec_inner:
    # Load 4 elements from A row
    vmovupd (%rdi,%rcx,8), %ymm2
    # Load 4 elements from B row
    vmovupd (%rsi,%rcx,8), %ymm3
    # Load 4 elements from x
    vmovupd (%r12,%rcx,8), %ymm6
    
    # FMA: sumA += A * x
    vfmadd231pd %ymm6, %ymm2, %ymm0
    # FMA: sumB += B * x
    vfmadd231pd %ymm6, %ymm3, %ymm1
    
    addq    $4, %rcx
    cmpq    %rbp, %rcx
    jle     .L_vec_inner

.L_scalar_inner:
    cmpq    %rbx, %rcx
    jge     .L_reduce
    
    # Scalar cleanup for remaining 1, 2, or 3 elements
    # Use xmm registers (lower 128 bits of ymm)
.L_scalar_loop:
    vmovsd  (%rdi,%rcx,8), %xmm2
    vmovsd  (%rsi,%rcx,8), %xmm3
    vmovsd  (%r12,%rcx,8), %xmm6
    vfmadd231sd %xmm6, %xmm2, %xmm0
    vfmadd231sd %xmm6, %xmm3, %xmm1
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .L_scalar_loop

.L_reduce:
    # Horizontal sum of ymm0 (sumA) and ymm1 (sumB)
    # Extract high 128 bits and add to low 128 bits
    vextractf128 $1, %ymm0, %xmm2
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm2, %xmm0, %xmm0
    vaddpd  %xmm3, %xmm1, %xmm1
    
    # Swap halves of xmm0/xmm1 and add
    vperm2f128 $1, %ymm0, %ymm0, %ymm2  # Not needed for xmm, use shufpd
    # Actually working on xmm0/xmm1 now.
    vshufpd $1, %xmm0, %xmm0, %xmm2     # swap the two doubles in xmm0
    vshufpd $1, %xmm1, %xmm1, %xmm3     # swap the two doubles in xmm1
    vaddsd  %xmm2, %xmm0, %xmm0         # sumA scalar in low 64 bits of xmm0
    vaddsd  %xmm3, %xmm1, %xmm1         # sumB scalar in low 64 bits of xmm1

    # Compute y[i] = alpha * sumA + beta * sumB
    vmulsd  %xmm4, %xmm0, %xmm0         # alpha * sumA
    vmulsd  %xmm5, %xmm1, %xmm1         # beta * sumB
    vaddsd  %xmm1, %xmm0, %xmm0         # result in xmm0

    # Store tmp[i] = sumA
    vmovsd  %xmm0, (%rdx)               # Wait, xmm0 is now alpha*sumA + beta*sumB? No.
    # xmm0 holds alpha*sumA. xmm1 holds beta*sumB. xmm0 += xmm1 -> result.
    # But we need to store sumA (original) to tmp.
    # We lost original sumA in xmm0.
    # Fix: save sumA before multiply.
    
    # Recalculate: We have sumA in xmm0 (before vmulsd) and sumB in xmm1.
    # Let's restart reduction logic slightly.

    # --- Correction Start ---
    # At label .L_reduce, we have sumA in ymm0, sumB in ymm1.
    # Reduce ymm0 -> xmm0 (sumA), ymm1 -> xmm1 (sumB).
    # Save sumA to tmp[i].
    # Compute y[i] = alpha*sumA + beta*sumB.
    # --- Correction End ---

    # Let's re-write the reduction block correctly.

.L_reduce_correct:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0         # xmm0 = sumA

    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vshufpd $1, %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1         # xmm1 = sumB

    # Store tmp[i] = sumA
    vmovsd  %xmm0, (%rdx)

    # y[i] = alpha * sumA + beta * sumB
    vmulsd  %xmm4, %xmm0, %xmm0         # xmm0 = alpha * sumA
    vmulsd  %xmm5, %xmm1, %xmm1         # xmm1 = beta * sumB
    vaddsd  %xmm1, %xmm0, %xmm0         # xmm0 = y[i]

    # Store y[i]
    vmovsd  %xmm0, (%r13)

    # Advance pointers for next row
    # A += n*8, B += n*8, tmp += 8, y += 8
    leaq    (%rdi,%rbx,8), %rdi
    leaq    (%rsi,%rbx,8), %rsi
    addq    $8, %rdx
    addq    $8, %r13

    incq    %rax
    cmpq    %rbx, %rax
    jl      .L_outer_loop

.L_end_outer:
    popq    %rbp
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
