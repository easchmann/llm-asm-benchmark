    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    # Save stack args to our local scratch
    movq    88(%rsp),  %rax   # w
    movq    %rax, (%rsp)      
    movq    96(%rsp),  %rax   # x
    movq    %rax, 8(%rsp)     
    movq    104(%rsp), %rax   # y
    movq    %rax, 16(%rsp)    
    movq    112(%rsp), %rax   # z
    movq    %rax, 24(%rsp)    

    vmovapd %xmm0, %xmm8      # alpha
    vmovapd %xmm1, %xmm9      # beta

    movq    %rdi, %r12        # n
    movq    %rsi, %r13        # A
    movq    %rdx, %r14        # u1
    movq    %rcx, %r15        # v1
    movq    %r8,  %rbx        # u2
    movq    %r9,  %r10        # v2

# ============ PHASE 1: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j] ============

    cmpq    $4, %r12
    jl      .Lp1_scalar

.Lp1_vec_out:
    xorq    %r11, %r11
.Lp1_vec_out_top:
    cmpq    %r12, %r11
    jge     .Lp1_done

    # row: A + r11*n *8
    movq    %r11, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rsi   # rsi = A row ptr

    vbroadcastsd (%r14,%r11,8), %ymm8    # u1[i] x4
    vbroadcastsd (%rbx,%r11,8), %ymm9    # u2[i] x4

    xorq    %rdx, %rdx           # j = 0
.Lp1_vec_in:
    movq    %r12, %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .Lp1_vec_tail

    vmovupd (%r15,%rdx,8), %ymm10
    vmovupd (%r10,%rdx,8), %ymm11
    vmulpd  %ymm8, %ymm10, %ymm10
    vmulpd  %ymm9, %ymm11, %ymm11
    vmovupd (%rsi,%rdx,8), %ymm12
    vaddpd  %ymm12, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm11, %ymm10
    vmovupd %ymm10, (%rsi,%rdx,8)
    addq    $4, %rdx
    jmp     .Lp1_vec_in

.Lp1_vec_tail:
    # scalar tail from rdx to r12-1
    vmovsd  (%r14,%r11,8), %xmm0
    vmovsd  (%rbx,%r11,8), %xmm1
.Lp1_vec_tail_loop:
    cmpq    %r12, %rdx
    jge     .Lp1_vec_out_next
    vmovsd  (%r15,%rdx,8), %xmm2
    vmovsd  (%r10,%rdx,8), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  (%rsi,%rdx,8), %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm2
    vmovsd  %xmm2, (%rsi,%rdx,8)
    incq    %rdx
    jmp     .Lp1_vec_tail_loop

.Lp1_vec_out_next:
    incq    %r11
    jmp     .Lp1_vec_out_top

.Lp1_scalar:
    xorq    %r11, %r11
.Lp1_scalar_out:
    cmpq    %r12, %r11
    jge     .Lp1_done

    movq    %r11, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rsi

    vmovsd  (%r14,%r11,8), %xmm0
    vmovsd  (%rbx,%r11,8), %xmm1

    xorq    %rdx, %rdx
.Lp1_scalar_in:
    cmpq    %r12, %rdx
    jge     .Lp1_scalar_out_next
    vmovsd  (%r15,%rdx,8), %xmm2
    vmovsd  (%r10,%rdx,8), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  (%rsi,%rdx,8), %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm2
    vmovsd  %xmm2, (%rsi,%rdx,8)
    incq    %rdx
    jmp     .Lp1_scalar_in

.Lp1_scalar_out_next:
    incq    %r11
    jmp     .Lp1_scalar_out

.Lp1_done:

# ============ PHASE 2: x[j] += beta * sum_i A[i,j] * y[i] + z[j] ============
# Rewrite: for each i: for each j: x[j] += beta*y[i]*A[i,j]
# Then: for each j: x[j] += z[j]

    movq    8(%rsp),  %r8       # r8 = x ptr
    movq    16(%rsp), %r9       # r9 = y ptr

    # Initialize x[j] = x[j] + z[j] first (before the loop)
    # Actually spec says update x by AT*y*beta + z. Adding z first or last doesn't matter
    # (same result, since floating pt add is not exact, but conventionally let's do
    #  accumulated = original + AT*y*beta + z, so do all in some order).
    # Standard cononical gemver does: x = x + beta*AT*y + z
    # To match reference compute (typically tested), let's add z after: 
    #   x += AT*y*beta; then x += z.
    # Actually many references do: x = x * 1 + beta * AT*y + z  (all in one).
    # Order of adds may matter for floating point.
    # Let's just do: for each j, x[j] = x[j] + sum_i beta*A[i,j]*y[i] + z[j]
    # but that would be different associativity. 
    # The spec: "Then add to x the transpose of the updated A applied to y, scaled by beta,
    # and also add z." — this suggests x = x + beta*AT*y + z (left to right).
    # So: x += (beta * AT * y) computed as sum_i A[i,j] * (beta*y[i])
    # then x += z.
    # Let's do it that way.

    movq    %r13, %rsi          # rsi = A row ptr
    xorq    %r11, %r11          # i = 0

    cmpq    $4, %r12
    jl      .Lp2_scalar_out

.Lp2_vec_out:
    cmpq    %r12, %r11
    jge     .Lp2_add_z

    vmovsd  (%r9,%r11,8), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0    # beta*y[i] (scalar)
    vbroadcastsd %xmm0, %ymm14

    xorq    %rdx, %rdx
.Lp2_vec_in:
    movq    %r12, %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .Lp2_vec_tail

    vmovupd (%rsi,%rdx,8), %ymm10
    vmulpd  %ymm14, %ymm10, %ymm10
    vmovupd (%r8,%rdx,8), %ymm11
    vaddpd  %ymm11, %ymm10, %ymm10
    vmovupd %ymm10, (%r8,%rdx,8)
    addq    $4, %rdx
    jmp     .Lp2_vec_in

.Lp2_vec_tail:
    cmpq    %r12, %rdx
    jge     .Lp2_vec_out_next
    vmovsd  (%rsi,%rdx,8), %xmm10
    vmulsd  %xmm0, %xmm10, %xmm10
    vmovsd  (%r8,%rdx,8), %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  %xmm10, (%r8,%rdx,8)
    incq    %rdx
    jmp     .Lp2_vec_tail

.Lp2_vec_out_next:
    addq    %r12, %rsi
    incq    %r11
    jmp     .Lp2_vec_out

.Lp2_scalar_out:
    cmpq    %r12, %r11
    jge     .Lp2_add_z

    vmovsd  (%r9,%r11,8), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0

    xorq    %rdx, %rdx
.Lp2_scalar_in:
    cmpq    %r12, %rdx
    jge     .Lp2_scalar_out_next
    vmovsd  (%rsi,%rdx,8), %xmm10
    vmulsd  %xmm0, %xmm10, %xmm10
    vmovsd  (%r8,%rdx,8), %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  %xmm10, (%r8,%rdx,8)
    incq    %rdx
    jmp     .Lp2_scalar_in

.Lp2_scalar_out_next:
    addq    %r12, %rsi
    incq    %r11
    jmp     .Lp2_scalar_out

.Lp2_add_z:
    movq    8(%rsp),  %r8       # x ptr
    movq    24(%rsp), %r10      # z ptr
    xorq    %rdx, %rdx

    cmpq    $4, %r12
    jl      .Lp2_zs
.Lp2_zv:
    movq    %r12, %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .Lp2_zv_tail

    vmovupd (%r8,%rdx,8), %ymm10
    vmovupd (%r10,%rdx,8), %ymm11
    vaddpd  %ymm10, %ymm11, %ymm10
    vmovupd %ymm10, (%r8,%rdx,8)
    addq    $4, %rdx
    jmp     .Lp2_zv

.Lp2_zv_tail:
    cmpq    %r12, %rdx
    jge     .Lp3_start
.Lp2_zt:
    cmpq    %r12, %rdx
    jge     .Lp3_start
    vmovsd  (%r8,%rdx,8), %xmm10
    vmovsd  (%r10,%rdx,8), %xmm11
    vaddsd  %xmm10, %xmm11, %xmm10
    vmovsd  %xmm10, (%r8,%rdx,8)
    incq    %rdx
    jmp     .Lp2_zt

.Lp2_zs:
    cmpq    %r12, %rdx
    jge     .Lp3_start
    vmovsd  (%r8,%rdx,8), %xmm10
    vmovsd  (%r10,%rdx,8), %xmm11
    vaddsd  %xmm10, %xmm11, %xmm10
    vmovsd  %xmm10, (%r8,%rdx,8)
    incq    %rdx
    jmp     .Lp2_zs

.Lp3_start:

# ============ PHASE 3: w[i] += alpha * sum_j A[i,j] * x[j] ============

    movq    (%rsp),  %r8        # w ptr
    movq    8(%rsp), %r9        # x ptr

    movq    %r13, %rsi
    xorq    %r11, %r11

    cmpq    $4, %r12
    jl      .Lp3_scalar_out

.Lp3_vec_out:
    cmpq    %r12, %r11
    jge     .Lp3_done

    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm15, %ymm15, %ymm15
    xorq    %rdx, %rdx

.Lp3_vec_in:
    movq    %r12, %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .Lp3_vec_tail

    vmovupd (%rsi,%rdx,8), %ymm10
    vmovupd (%r9,%rdx,8), %ymm11
    vmulpd  %ymm10, %ymm11, %ymm10
    vaddpd  %ymm0, %ymm10, %ymm0
    addq    $4, %rdx
    jmp     .Lp3_vec_in

.Lp3_vec_tail:
    cmpq    %r12, %rdx
    jge     .Lp3_vec_reduce
.Lp3_vec_tail_loop:
    cmpq    %r12, %rdx
    jge     .Lp3_vec_reduce
    vmovsd  (%rsi,%rdx,8), %xmm10
    vmovsd  (%r9,%rdx,8), %xmm11
    vmulsd  %xmm10, %xmm11, %xmm10
    vaddsd  %xmm15, %xmm10, %xmm15    # use low of ymm15
    incq    %rdx
    jmp     .Lp3_vec_tail_loop

.Lp3_vec_reduce:
    vextractf128 $1, %ymm0, %xmm10
    vaddpd  %xmm0, %xmm10, %xmm11     # xmm11 = [a0+a2, a1+a3]
    vpermilpd $1, %xmm11, %xmm12
    vaddsd  %xmm11, %xmm12, %xmm11    # xmm11 = a0+a1+a2+a3
    vaddsd  %xmm15, %xmm11, %xmm11    # add tail
    vmulsd  %xmm8, %xmm11, %xmm11     # alpha * sum
    vmovsd  (%r8,%r11,8), %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vmovsd  %xmm11, (%r8,%r11,8)

    addq    %r12, %rsi
    incq    %r11
    jmp     .Lp3_vec_out

.Lp3_scalar_out:
    cmpq    %r12, %r11
    jge     .Lp3_done

    vpxor   %ymm15, %ymm15, %ymm15
    xorq    %rdx, %rdx

.Lp3_scalar_in:
    cmpq    %r12, %rdx
    jge     .Lp3_scalar_reduce
    vmovsd  (%rsi,%rdx,8), %xmm10
    vmovsd  (%r9,%rdx,8), %xmm11
    vmulsd  %xmm10, %xmm11, %xmm10
    vaddsd  %xmm15, %xmm10, %xmm15
    incq    %rdx
    jmp     .Lp3_scalar_in

.Lp3_scalar_reduce:
    vmulsd  %xmm8, %xmm15, %xmm15
    vmovsd  (%r8,%r11,8), %xmm12
    vaddsd  %xmm12, %xmm15, %xmm12
    vmovsd  %xmm12, (%r8,%r11,8)

    addq    %r12, %rsi
    incq    %r11
    jmp     .Lp3_scalar_out

.Lp3_done:
    vzeroupper

    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
