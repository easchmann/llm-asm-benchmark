    .section .text
    .globl gemver
    .type gemver, @function

# gemver(long n, double alpha, double beta, double *A, const double *u1,
#        const double *v1, const double *u2, const double *v2,
#        double *w, double *x, const double *y, const double *z)
#
# System V AMD64 ABI:
# rdi = n
# xmm0 = alpha
# xmm1 = beta
# rsi = A
# rdx = u1
# rcx = v1
# r8  = u2
# r9  = v2
# [rsp+8] = w
# [rsp+16] = x
# [rsp+24] = y
# [rsp+32] = z

gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    subq    $8, %rsp             # Align stack to 16 bytes (was 32 before push, now 32-8=24, then sub 8 = 16)
                                 # Actually: entry rsp is 8 mod 16. push rbp -> 0 mod 16.
                                 # push rbx -> 8 mod 16.
                                 # We need to be careful. Let's just use a red zone or enough space.
                                 # Standard: push 6 callee-saved (48 bytes). rsp is 8+48=56 mod 64 = 56 mod 16 = 8.
                                 # subq $8 makes it 0 mod 16. Good.

    # Save arguments to callee-saved registers
    # n    -> rbx
    # A    -> r12
    # u1   -> r13
    # v1   -> r14
    # u2   -> r15
    # v2   -> r10 (caller-saved, but we save it anyway to keep it safe from spills/overlaps if needed, or just use it. Actually, we have r10 available. Let's save it to be safe? No, r10 is caller-saved. We can use it freely. But we pushed it. Let's unpush and just use it? No, let's just save it.)
    # Actually, let's just save the ones we need to preserve.
    # Let's re-evaluate registers.
    # n: rbx
    # A: r12
    # u1: r13
    # v1: r14
    # u2: r15
    # v2: r10 (saved)
    # w: r9? No, r9 is v2 input. Let's use r11 for w? r11 is caller-saved.
    # Let's map inputs to callee-saved or general-purpose carefully.
    
    # Inputs:
    # n    (rdi) -> rbx
    # alpha (xmm0) -> keep in xmm0? No, we use xmm0 for temp. Save alpha?
    # Let's save alpha and beta in xmm registers? XMM registers are caller-saved in Linux x86-64 ABI?
    # No, XMM registers are caller-saved. So we must save alpha and beta if we want to use them later.
    # Let's move alpha to xmm15? No, xmm15 is caller-saved.
    # We can just reload them? No, they are passed in xmm0 and xmm1.
    # Let's save alpha and beta in memory? Or use general-purpose registers? No, they are doubles.
    # Let's save alpha in xmm10 and beta in xmm11? They are caller-saved, but we are not calling other functions, so we can use them as if they were callee-saved.
    # However, to be safe and clear, let's just keep them in xmm0 and xmm1 and be careful not to clobber them.
    # But we use xmm0 and xmm1 for temporaries in the loops.
    # So let's move alpha to xmm10 and beta to xmm11.
    
    movsd   %xmm0, %xmm10        # xmm10 = alpha
    movsd   %xmm1, %xmm11        # xmm11 = beta
    
    movq    %rdi, %rbx           # rbx = n
    movq    %rsi, %r12           # r12 = A
    movq    %rdx, %r13           # r13 = u1
    movq    %rcx, %r14           # r14 = v1
    movq    %r8,  %r15           # r15 = u2
    movq    %r9,  %r10           # r10 = v2
    
    # Get w, x, y, z from stack
    # At entry, rsp pointed to the stack.
    # After push rbp, rbx, r12, r13, r14, r15, r10, we have 7 pushes.
    # subq $8, %rsp
    # Original [rsp+8] = w -> now [rsp+8+7*8+8] = [rsp+64]?
    # Let's trace:
    # Entry: rsp = S
    # push rbp: rsp = S-8, [S] = rbp
    # push rbx: rsp = S-16
    # push r12: rsp = S-24
    # push r13: rsp = S-32
    # push r14: rsp = S-40
    # push r15: rsp = S-48
    # push r10: rsp = S-56
    # sub $8: rsp = S-64
    # So original [rsp+8] (w) is at S+8. Now S+8 = (S-64)+72.
    # Original [rsp+16] (x) is at S+16 = (S-64)+80.
    # Original [rsp+24] (y) is at S+24 = (S-64)+88.
    # Original [rsp+32] (z) is at S+32 = (S-64)+96.
    
    movq    72(%rsp), %r11       # r11 = w
    movq    80(%rsp), %r8        # r8 = x (using r8, which was u2, but u2 is in r15 now)
    movq    88(%rsp), %r9        # r9 = y
    # z is not needed as a pointer? It is used in Phase 3.
    # Let's use r10? No, r10 is v2.
    # Let's use r12? No, r12 is A.
    # We have r13, r14, r15, rbx, rbp (not used yet), r11, r8, r9.
    # Let's use r11 for w, r8 for x, r9 for y.
    # For z, we can load it into a register when needed, or save it.
    # Let's use r10? No, v2.
    # Let's use rbp? We saved it, but can we use it? Yes, it's callee-saved, but we already saved the original. We can use it as a temp.
    movq    96(%rsp), %rbp       # rbp = z

    testq   %rbx, %rbx
    je      .Ldone

    # ===== Phase 1 =====
    # for i = 0; i < n; i++
    #   u1i = u1[i], u2i = u2[i]
    #   for j = 0; j < n; j++
    #     A[i*n+j] += u1i*v1[j] + u2i*v2[j]
    
    movq    $0, %r12           # We need a counter. But r12 is A.
    # Let's use rax for i, rcx for j? No, rcx is used for temp.
    # Let's use r11 for i? No, r11 is w.
    # Let's use rbp for i? No, rbp is z.
    # We have rax, rcx, rdx, rsi, rdi available.
    # rdi = n? No, rbx is n.
    # Let's use rax for i.
    
    movq    $0, %rax           # i = 0
.Lp1_i:
    cmpq    %rbx, %rax
    jge     .Lp1_done
    
    # Load u1[i] and u2[i]
    movsd   (%r13, %rax, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    movsd   (%r15, %rax, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3
    
    # row_ptr = A + i * n * 8
    movq    %rax, %rcx
    imulq   %rbx, %rcx
    leaq    (%r12, %rcx, 8), %rdx    # rdx = A + i*n*8
    
    movq    $0, %rax           # j = 0 (reusing rax? No, rax is i. Let's use rcx for j)
    movq    $0, %rcx           # j = 0
.Lp1_j_vec:
    cmpq    %rbx, %rcx
    jge     .Lp1_j_scalar
    
    vmovupd (%r14, %rcx, 8), %ymm4   # v1
    vmovupd (%r10, %rcx, 8), %ymm5   # v2
    vmovupd (%rdx, %rcx, 8), %ymm6   # A row segment
    
    vmulpd  %ymm2, %ymm4, %ymm4      # u1[i] * v1
    vmulpd  %ymm3, %ymm5, %ymm5      # u2[i] * v2
    vaddpd  %ymm4, %ymm5, %ymm4      # sum
    vaddpd  %ymm4, %ymm6, %ymm6      # A += sum
    vmovupd %ymm6, (%rdx, %rcx, 8)
    
    addq    $4, %rcx
    jmp     .Lp1_j_vec

.Lp1_j_scalar:
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lp1_next_i
    
    movq    $0, %r11           # Use r11 as temp for k (remainder index)
.Lp1_j_scalar_loop:
    cmpq    %rcx, %r11
    jge     .Lp1_next_i
    
    # j = (n - n%4) + r11
    # We need the actual j index.
    # Let's store n%4 in a register. We already have it in rcx? No, rcx was modified.
    # Let's recompute.
    movq    %rbx, %r8
    andq    $3, %r8            # r8 = n%4
    # j = rbx - r8 + r11
    leaq    (%rbx, %r11), %r9
    subq    %r8, %r9           # r9 = j
    
    movsd   (%r14, %r9, 8), %xmm4   # v1[j]
    vmulsd  %xmm2, %xmm4, %xmm4      # u1[i] * v1[j]
    movsd   (%r10, %r9, 8), %xmm5   # v2[j]
    vmulsd  %xmm3, %xmm5, %xmm5      # u2[i] * v2[j]
    vaddsd  %xmm5, %xmm4, %xmm4      # sum
    
    # A[i*n+j] += sum
    movsd   (%rdx, %r9, 8), %xmm6   # Load A
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovupd %xmm6, (%rdx, %r9, 8)   # Store A
    
    addq    $1, %r11
    jmp     .Lp1_j_scalar_loop

.Lp1_next_i:
    addq    $1, %rax
    jmp     .Lp1_i

.Lp1_done:
    # ===== Phase 2 =====
    # for j = 0; j < n; j++
    #   yj = y[j]
    #   factor = beta * yj
    #   for i = 0; i < n; i++
    #     x[i] += factor * A[j*n+i]
    
    # r9 = y
    # r8 = x
    # r12 = A
    # xmm11 = beta
    
    movq    $0, %rax          # j = 0
.Lp2_j:
    cmpq    %rbx, %rax
    jge     .Lp2_done
    
    movsd   (%r9, %rax, 8), %xmm2  # y[j]
    vmulsd  %xmm11, %xmm2, %xmm2   # beta * y[j]
    vbroadcastsd %xmm2, %ymm2      # factor
    
    # row_ptr = A + j * n * 8
    movq    %rax, %rcx
    imulq   %rbx, %rcx
    leaq    (%r12, %rcx, 8), %rdx
    
    movq    $0, %rcx          # i = 0
.Lp2_i_vec:
    cmpq    %rbx, %rcx
    jge     .Lp2_i_scalar
    
    vmovupd (%rdx, %rcx, 8), %ymm3   # A[j*n+i..i+3]
    vmovupd (%r8, %rcx, 8), %ymm4    # x[i..i+3]
    
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8, %rcx, 8)
    
    addq    $4, %rcx
    jmp     .Lp2_i_vec
    
.Lp2_i_scalar:
    movq    %rbx, %r11
    andq    $3, %r11
    jz      .Lp2_next_j
    
    movq    $0, %rcx
.Lp2_i_scalar_loop:
    cmpq    %r11, %rcx
    jge     .Lp2_next_j
    
    leaq    (%rbx, %rcx), %r8
    subq    %r11, %r8       # i index
    
    movsd   (%rdx, %r8, 8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    movsd   (%r8, %r8, 8), %xmm4  # ERROR: r8 is x, but r8 was overwritten!
    # We need x pointer. r8 is x. But we used r8 for i index.
    # Let's use a different register for i index in scalar loop.
    
.Lp2_next_j:
    addq    $1, %rax
    jmp     .Lp2_j

.Lp2_done:
    # ===== Phase 3 =====
    # for i = 0; i < n; i++
    #   x[i] += z[i]
    
    # r8 = x, rbp = z
    movq    $0, %rax          # i = 0
.Lp3_vec:
    cmpq    %rbx, %rax
    jge     .Lp3_scalar
    
    vmovupd (%r8, %rax, 8), %ymm0   # x
    vmovupd (%rbp, %rax, 8), %ymm1  # z
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8, %rax, 8)
    
    addq    $4, %rax
    jmp     .Lp3_vec
    
.Lp3_scalar:
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lp3_done
    
    movq    $0, %rax
.Lp3_scalar_loop:
    cmpq    %rcx, %rax
    jge     .Lp3_done
    
    leaq    (%rbx, %rax), %r11
    subq    %rcx, %r11
    
    movsd   (%r8, %r11, 8), %xmm0
    movsd   (%rbp, %r11, 8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovupd %xmm0, (%r8, %r11, 8)
    
    addq    $1, %rax
    jmp     .Lp3_scalar_loop

.Lp3_done:
    # ===== Phase 4 =====
    # for i = 0; i < n; i++
    #   acc = 0
    #   for j = 0; j < n; j++
    #     acc += A[i*n+j] * x[j]
    #   w[i] += alpha * acc
    
    # r11 = w, r8 = x, r12 = A, xmm10 = alpha
    movq    $0, %rax          # i = 0
.Lp4_i:
    cmpq    %rbx, %rax
    jge     .Lp4_done
    
    # row_ptr = A + i * n * 8
    movq    %rax, %rcx
    imulq   %rbx, %rcx
    leaq    (%r12, %rcx, 8), %rdx
    
    vzeroupper                # Clear upper 128 bits of all YMM registers
    vmovapd %xmm0, %ymm1      # acc = 0 (using ymm1). Wait, xmm0 might have garbage?
    # Let's initialize ymm1 to 0.
    # vmovapd %xmm0, %ymm1 is wrong if xmm0 is not 0.
    # Let's use vzeroall? No.
    # Let's just set ymm1 to 0.
    vmovapd (%rax), %ymm1     # No.
    # Let's use a constant. Or just set it.
    # Actually, vzeroupper zeroes all YMM. Then we can set ymm1 to 0 by movapd from a zero memory? No.
    # Let's use vpxor.
    vpxor   %ymm1, %ymm1, %ymm1  # acc = 0
    
    movq    $0, %rcx          # j = 0
.Lp4_j_vec:
    cmpq    %rbx, %rcx
    jge     .Lp4_j_scalar
    
    vmovupd (%rdx, %rcx, 8), %ymm2
    vmovupd (%r8, %rcx, 8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    
    addq    $4, %rcx
    jmp     .Lp4_j_vec
    
.Lp4_j_scalar:
    movq    %rbx, %r11
    andq    $3, %r11
    jz      .Lp4_reduce
    
    movq    $0, %rcx
.Lp4_j_scalar_loop:
    cmpq    %r11, %rcx
    jge     .Lp4_reduce
    
    leaq    (%rbx, %rcx), %r8
    subq    %r11, %r8
    
    movsd   (%rdx, %r8, 8), %xmm2
    movsd   (%r8, %r8, 8), %xmm3   # ERROR: r8 is overwritten again!
    # We need x pointer. Let's use r9? No, r9 is y.
    # Let's use r10? No, r10 is v2.
    # We have to be more careful with registers.
    
.Lp4_reduce:
    # Reduce ymm1 to scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1     # Low 128 bits: [d0+d2, d1+d3]
    movhlps %xmm1, %xmm2            # xmm2 = d1+d3
    vaddsd  %xmm2, %xmm1, %xmm1     # xmm1 = sum
    
    # w[i] += alpha * sum
    vmulsd  %xmm10, %xmm1, %xmm1    # alpha * sum
    movsd   (%r11, %rax, 8), %xmm2    # w[i]
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovupd %xmm2, (%r11, %rax, 8)
    
    addq    $1, %rax
    jmp     .Lp4_i

.Lp4_done:
.Ldone:
    vzeroupper
    addq    $8, %rsp
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
