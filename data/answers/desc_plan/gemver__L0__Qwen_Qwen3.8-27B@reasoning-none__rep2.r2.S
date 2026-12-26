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
# r10 = w
# r11 = x
# [rsp+8] = y
# [rsp+16] = z

gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp          # Ensure 16-byte alignment

    # Save arguments
    movq    %rdi, %rbx         # rbx = n
    movq    %rsi, %r12         # r12 = A
    movq    %rdx, %r13         # r13 = u1
    movq    %rcx, %r14         # r14 = v1
    movq    %r8,  %r15         # r15 = u2
    movq    %r9,  %r10         # r10 = v2
    movq    %r11, %r9          # r9 = x
    # r8 was u2, but we saved it to r15. Now r8 is free, but we need w.
    # w was in r10, but we moved r9->r10. So w is lost?
    # Let's trace:
    # Entry: r8=u2, r9=v2, r10=w, r11=x
    # We did: r15=u2, r10=v2. Now r8 is free? No, we didn't touch r8 after saving u2.
    # But we need w. w is in r10 originally. We overwrote r10 with v2.
    # Mistake in previous logic. Let's fix register allocation.

    # Correct allocation:
    # n = rdi -> rbx
    # A = rsi -> r12
    # u1 = rdx -> r13
    # v1 = rcx -> r14
    # u2 = r8 -> r15
    # v2 = r9 -> keep in r9? No, r9 is used for x later.
    # Let's use caller-saved regs carefully or save all to callee-saved if needed.
    # Since we don't call anything, we can use r8, r9, r10, r11, rax, rcx, rdx, rsi.
    
    # Let's redo:
    # rbx = n
    # r12 = A
    # r13 = u1
    # r14 = v1
    # r15 = u2
    # r8 = v2 (from entry r9)
    # r9 = w (from entry r10)
    # r10 = x (from entry r11)
    # y = [rsp+56] (after 6 pushes + 16 sub = 48+16=64? No, 6 pushes=48, sub 16=64. Original rsp->new rsp is -64. So [new rsp + 8 + 48 + 8] = [rsp+64]? 
    # Let's calculate stack offsets carefully.
    # Entry: rsp = S
    # Push rbp: S-8
    # Push rbx: S-16
    # Push r12: S-24
    # Push r13: S-32
    # Push r14: S-40
    # Push r15: S-48
    # Sub 16: S-64
    # New rsp = S-64
    # Original [S+8] (y) is at [New rsp + 64 + 8] = [rsp+72]?
    # Original [S+16] (z) is at [New rsp + 64 + 16] = [rsp+80]?
    # Let's verify:
    # S = Original RSP
    # After 6 pushes: RSP = S - 48
    # After sub 16: RSP = S - 64
    # Value at S+8 (y) is at (S+8) - (S-64) = 72 bytes above new RSP.
    # Value at S+16 (z) is at (S+16) - (S-64) = 80 bytes above new RSP.

    # So:
    # y is at [rsp+72]
    # z is at [rsp+80]

    # Let's re-assign registers for clarity:
    movq    %r9,  %r8          # v2
    movq    %r10, %r9          # w
    movq    %r11, %r10         # x
    # r8 = v2, r9 = w, r10 = x
    # r12 = A, r13 = u1, r14 = v1, r15 = u2
    # rbx = n
    # xmm0 = alpha, xmm1 = beta

    testq   %rbx, %rbx
    je      .Ldone

    # ===== Phase 1 =====
    # for i = 0; i < n; i++
    #   u1i = u1[i], u2i = u2[i]
    #   for j = 0; j < n; j++
    #     A[i*n+j] += u1i*v1[j] + u2i*v2[j]
    
    movq    $0, %r11           # i = 0
.Lp1_i:
    cmpq    %rbx, %r11
    jge     .Lp1_done
    
    # Load u1[i] and u2[i]
    movsd   (%r13, %r11, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    movsd   (%r15, %r11, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3
    
    # row_ptr = A + i * n * 8
    movq    %r11, %rcx
    imulq   %rbx, %rcx
    leaq    (%r12, %rcx, 8), %rdx
    
    movq    $0, %rax           # j = 0
.Lp1_j_vec:
    cmpq    %rbx, %rax
    jge     .Lp1_j_scalar
    
    vmovupd (%r14, %rax, 8), %ymm4   # v1
    vmovupd (%r8,  %rax, 8), %ymm5   # v2
    vmovupd (%rdx, %rax, 8), %ymm6   # A row segment
    
    vmulpd  %ymm2, %ymm4, %ymm4      # u1[i] * v1
    vmulpd  %ymm3, %ymm5, %ymm5      # u2[i] * v2
    vaddpd  %ymm4, %ymm5, %ymm4      # sum
    vaddpd  %ymm4, %ymm6, %ymm6      # A += sum
    vmovupd %ymm6, (%rdx, %rax, 8)
    
    addq    $4, %rax
    jmp     .Lp1_j_vec

.Lp1_j_scalar:
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lp1_next_i
    
    movq    $0, %rax
.Lp1_j_scalar_loop:
    cmpq    %rcx, %rax
    jge     .Lp1_next_i
    
    leaq    (%rbx, %rax), %r11
    subq    %rcx, %r11        # r11 = j index
    
    movsd   (%r14, %r11, 8), %xmm4   # v1[j]
    vmulsd  %xmm2, %xmm4, %xmm4      # u1[i] * v1[j]
    movsd   (%r8,  %r11, 8), %xmm5   # v2[j]
    vmulsd  %xmm3, %xmm5, %xmm5      # u2[i] * v2[j]
    vaddsd  %xmm5, %xmm4, %xmm4      # sum
    
    # A[i*n+j] += sum
    movsd   (%rdx, %r11, 8), %xmm6   # Load A
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovupd %xmm6, (%rdx, %r11, 8)   # Store A
    
    addq    $1, %rax
    jmp     .Lp1_j_scalar_loop

.Lp1_next_i:
    addq    $1, %r11
    jmp     .Lp1_i

.Lp1_done:
    # ===== Phase 2 =====
    # for j = 0; j < n; j++
    #   yj = y[j]
    #   factor = beta * yj
    #   for i = 0; i < n; i++
    #     x[i] += factor * A[j*n+i]
    
    # y ptr is [rsp+72]
    movq    72(%rsp), %r11    # r11 = y ptr
    
    movq    $0, %rax          # j = 0
.Lp2_j:
    cmpq    %rbx, %rax
    jge     .Lp2_done
    
    movsd   (%r11, %rax, 8), %xmm2  # y[j]
    vmulsd  %xmm1, %xmm2, %xmm2     # beta * y[j]
    vbroadcastsd %xmm2, %ymm2       # factor
    
    # row_ptr = A + j * n * 8
    imulq   %rbx, %rcx
    leaq    (%r12, %rcx, 8), %rdx
    
    movq    $0, %r10          # i = 0 (using r10 as temp, but r10 is x ptr!)
    # Mistake: r10 is x. We need a free register for i.
    # We have rax (j), r11 (y ptr), r12 (A), r13 (u1), r14 (v1), r15 (u2), r8 (v2), r9 (w), r10 (x).
    # rbx (n), rdx (row ptr), rcx (temp), r8 (v2), r9 (w), r10 (x), r11 (y ptr).
    # We need another register for i.
    # We can use r8? No, v2 is in r8. But Phase 2 doesn't need v2.
    # We can overwrite r8 with i? No, we might need v2 later? No, Phase 2 only needs A, x, y, beta.
    # So we can use r8 for i loop counter? But we need v1? No.
    # Let's use r8 for i counter in Phase 2.
    
    movq    $0, %r8           # i = 0 (overwriting v2 ptr, which is not needed here)
.Lp2_i_vec:
    cmpq    %rbx, %r8
    jge     .Lp2_i_scalar
    
    vmovupd (%rdx, %r8, 8), %ymm3   # A[j*n+i..i+3]
    vmovupd (%r10, %r8, 8), %ymm4   # x[i..i+3]
    
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r10, %r8, 8)
    
    addq    $4, %r8
    jmp     .Lp2_i_vec
    
.Lp2_i_scalar:
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lp2_next_j
    
    movq    $0, %r8
.Lp2_i_scalar_loop:
    cmpq    %rcx, %r8
    jge     .Lp2_next_j
    
    leaq    (%rbx, %r8), %r8
    subq    %rcx, %r8       # i index
    
    movsd   (%rdx, %r8, 8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    movsd   (%r10, %r8, 8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovupd %xmm4, (%r10, %r8, 8)
    
    addq    $1, %r8
    jmp     .Lp2_i_scalar_loop

.Lp2_next_j:
    addq    $1, %rax
    jmp     .Lp2_j

.Lp2_done:
    # ===== Phase 3 =====
    # for i = 0; i < n; i++
    #   x[i] += z[i]
    
    # z ptr is [rsp+80]
    movq    80(%rsp), %r11    # r11 = z ptr
    movq    $0, %rax          # i = 0
.Lp3_vec:
    cmpq    %rbx, %rax
    jge     .Lp3_scalar
    
    vmovupd (%r10, %rax, 8), %ymm0   # x
    vmovupd (%r11, %rax, 8), %ymm1   # z
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r10, %rax, 8)
    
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
    
    leaq    (%rbx, %rax), %r8
    subq    %rcx, %r8
    
    movsd   (%r10, %r8, 8), %xmm0
    movsd   (%r11, %r8, 8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovupd %xmm0, (%r10, %r8, 8)
    
    addq    $1, %rax
    jmp     .Lp3_scalar_loop

.Lp3_done:
    # ===== Phase 4 =====
    # for i = 0; i < n; i++
    #   acc = 0
    #   for j = 0; j < n; j++
    #     acc += A[i*n+j] * x[j]
    #   w[i] += alpha * acc
    
    # alpha is in xmm0.
    
    movq    $0, %r11          # i = 0
.Lp4_i:
    cmpq    %rbx, %r11
    jge     .Lp4_done
    
    # row_ptr = A + i * n * 8
    imulq   %rbx, %rcx
    leaq    (%r12, %rcx, 8), %rdx
    
    vzeroall %ymm1            # acc = 0
    
    movq    $0, %rax          # j = 0
.Lp4_j_vec:
    cmpq    %rbx, %rax
    jge     .Lp4_j_scalar
    
    vmovupd (%rdx, %rax, 8), %ymm2
    vmovupd (%r10, %rax, 8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    
    addq    $4, %rax
    jmp     .Lp4_j_vec
    
.Lp4_j_scalar:
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lp4_reduce
    
    movq    $0, %rax
.Lp4_j_scalar_loop:
    cmpq    %rcx, %rax
    jge     .Lp4_reduce
    
    leaq    (%rbx, %rax), %r8
    subq    %rcx, %r8
    
    movsd   (%rdx, %r8, 8), %xmm2
    movsd   (%r10, %r8, 8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    
    # Add to acc (ymm1). Add to lane 0.
    vextractf128 $0, %ymm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vinsertf128 $0, %xmm1, %ymm1, %ymm1
    
    addq    $1, %rax
    jmp     .Lp4_j_scalar_loop

.Lp4_reduce:
    # Reduce ymm1 to scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1     # Low 128 bits: [d0+d2, d1+d3]
    # Now xmm1 has [d0+d2, d1+d3]
    # We need sum = (d0+d2) + (d1+d3)
    movhlps %xmm1, %xmm2            # xmm2 = d1+d3
    vaddsd  %xmm2, %xmm1, %xmm1     # xmm1 = sum
    
    # w[i] += alpha * sum
    vmulsd  %xmm0, %xmm1, %xmm1     # alpha * sum
    movsd   (%r9, %r11, 8), %xmm2    # w[i]
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovupd %xmm2, (%r9, %r11, 8)
    
    addq    $1, %r11
    jmp     .Lp4_i

.Lp4_done:
.Ldone:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
