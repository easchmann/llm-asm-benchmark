    .file   "mm2.s"
    .text
    .globl  mm2
    .type   mm2, @function

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    48(%rsp), %r10    # B
    movq    56(%rsp), %r11    # C
    movq    64(%rsp), %r12    # D

    # alpha is in xmm0, beta in xmm1
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # r8 = tmp, r9 = A

    # ===== Phase 1: tmp = alpha * A * B =====
    # r15 will be used as pointer to A
    movq    %r9, %r15

    movq    $0, %rbx          # i = 0
.Lp1_outer:
    cmpq    %rdi, %rbx
    jge     .Lp1_done

    # r13 = &tmp[i][0]
    movq    %rsi, %rax
    imulq   %rbx, %rax
    leaq    (%r8, %rax, 8), %r13

    # r14 = &A[i][0]
    movq    %rdx, %rax
    imulq   %rbx, %rax
    leaq    (%r15, %rax, 8), %r14

    # Zero tmp row: nj elements
    # We need to zero out the entire row of tmp (nj doubles)
    # r13 points to start, we go up to r13 + nj*8
    leaq    (%r13, %rsi, 8), %rax   # end = r13 + nj*8
    vpxor   %xmm0, %xmm0, %xmm0     # use xmm0 temporarily, but we need alpha later
    # Actually, let's use a different register for zero. Let's use xmm2.
    vpxor   %xmm2, %xmm2, %xmm2

.Lzero_loop:
    # Check if at least 4 doubles (32 bytes) fit and are aligned? 
    # The plan says: "vector and scalar parts over nj". 
    # The previous code tried to align to 32 bytes but that's complex.
    # Let's simplify: just loop scalar or vector? 
    # Given "Do not assume particular values" and "sizes are at least 1",
    # and the plan mentions "vector part j < nj & -4 step 4, scalar tail".
    # This implies we process 4 at a time if possible.
    # However, alignment of tmp[i] might not be 32-byte aligned.
    # tmp is a pointer passed in. We don't know its alignment.
    # So we should probably just do scalar for zeroing to be safe, 
    # OR use unaligned vectors (vmovdqu). The plan says "Unaligned vector loads and stores".
    # So we can use vmovdqu.
    
    # Let's restart the zeroing logic with vmovdqu.
    # We have r13 as start, rax as end (r13 + nj*8).
    # Wait, I already computed rax above.
    
    # Let's re-do the zeroing properly.
    # I'll clear the row in chunks of 4 (32 bytes) using vmovdqu, then scalar tail.
    
    # Reload pointers to be safe as the previous code modified them.
    movq    %r8, %r13
    movq    %rsi, %rax
    imulq   %rbx, %rax
    leaq    (%r13, %rax, 8), %r13   # r13 = &tmp[i][0]
    
    leaq    (%r13, %rsi, 8), %rax   # rax = end pointer
    
    # Zero vector part
.Lzero_vec:
    # Check if 32 bytes fit
    movq    %r13, %rcx
    andq    $-32, %rcx
    # Actually, simpler: check if (rax - r13) >= 32
    leaq    -32(%rax), %rcx
    cmpq    %rcx, %r13
    jg      .Lzero_scalar
    vinsertf128 $1, %xmm2, %ymm2, %ymm2
    vmovdqu %ymm2, (%r13)
    addq    $32, %r13
    jmp     .Lzero_vec
.Lzero_scalar:
    cmpq    %r13, %rax
    je      .Lzero_done
    movsd   %xmm2, (%r13)
    addq    $8, %r13
    jmp     .Lzero_scalar
.Lzero_done:

    # k loop
    movq    $0, %rbp          # k = 0
.Lp1_k:
    cmpq    %rdx, %rbp
    jge     .Lp1_next_i

    # s = alpha * A[i][k]
    # r14 points to A[i][0], so A[i][k] is at r14 + k*8
    leaq    (%r14, %rbp, 8), %r10   # r10 = &A[i][k] (using r10 temporarily, it holds B but we reload B each k)
    movsd   (%r10), %xmm3            # xmm3 = A[i][k]
    vmulsd  %xmm0, %xmm3, %xmm3      # xmm3 = alpha * A[i][k]
    # Broadcast s to ymm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3
    vshufpd   $0, %ymm3, %ymm3, %ymm3 # ymm3 = broadcast s

    # r15 is A, we need B row k. B is in r10? No, r10 was B at start. 
    # Wait, I used r10 for A[i][k] above. I need to restore B pointer or use another reg.
    # Let's use r11? No r11 is C.
    # Let's use the fact that we can compute B pointer from r10 (which is B base) and rbp (k).
    # But I overwrote r10. 
    # Let's use a different register for the temporary A[i][k] address.
    # We can use rax? No, rax is used for loop bounds.
    # Let's just compute the address directly in the movsd.
    
    # Re-do s calculation safely.
    # r14 = &A[i][0]
    # A[i][k] is at (r14 + rbp*8)
    movsd   (%r14, %rbp, 8), %xmm3   # xmm3 = A[i][k]
    vmulsd  %xmm0, %xmm3, %xmm3      # xmm3 = alpha * A[i][k]
    vinsertf128 $1, %xmm3, %ymm3, %ymm3
    vshufpd   $0, %ymm3, %ymm3, %ymm3 # ymm3 = broadcast s

    # Now process B row k
    # B is at r10 (from start). Row k is at r10 + k * nj * 8
    movq    %rsi, %rax
    imulq   %rbp, %rax
    leaq    (%r10, %rax, 8), %r14    # r14 = &B[k][0] (overwriting A row ptr, which is fine for this inner loop)
    
    # tmp row is at r13? No, r13 was modified in zeroing.
    # We need to reset r13 to &tmp[i][0] for the j loop accumulation.
    movq    %r8, %r13
    movq    %rsi, %rax
    imulq   %rbx, %rax
    leaq    (%r13, %rax, 8), %r13    # r13 = &tmp[i][0]

    # j loop: tmp[i][j] += s * B[k][j]
    # r13 points to tmp[i][0]
    # r14 points to B[k][0]
    # Loop nj times
    
    # Vector part: 4 at a time
    leaq    (%r14, %rsi, 8), %rax     # rax = end of B row (r14 + nj*8)
.Lp1_j_vec:
    leaq    -32(%rax), %rcx
    cmpq    %rcx, %r14
    jg      .Lp1_j_scalar
    vmovdqu (%r14), %ymm4             # load B[k][j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm4       # * s
    vmovdqu (%r13), %ymm5             # load tmp[i][j..j+3]
    vaddpd  %ymm5, %ymm4, %ymm5       # += 
    vmovdqu %ymm5, (%r13)             # store
    addq    $32, %r13
    addq    $32, %r14
    jmp     .Lp1_j_vec
.Lp1_j_scalar:
    cmpq    %r14, %rax
    je      .Lp1_j_done
    movsd   (%r14), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    movsd   (%r13), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm5
    movsd   %xmm5, (%r13)
    addq    $8, %r13
    addq    $8, %r14
    jmp     .Lp1_j_scalar
.Lp1_j_done:

    incq    %rbp
    jmp     .Lp1_k
.Lp1_next_i:
    incq    %rbx
    jmp     .Lp1_outer
.Lp1_done:

    # ===== Phase 2: D = beta * D + tmp * C =====
    # We need beta. It was in xmm1.
    # But we used xmm0 for alpha. We didn't destroy xmm1.
    # Let's broadcast beta to ymm1 for vector use? 
    # Or just use scalar mul for scaling D row? 
    # The plan says "Scale the D row by beta (vector and scalar parts over nl)".
    
    # Let's prepare beta broadcast.
    vinsertf128 $1, %xmm1, %ymm1, %ymm1
    vshufpd   $0, %ymm1, %ymm1, %ymm1 # ymm1 = broadcast beta

    movq    $0, %rbx          # i = 0
.Lp2_outer:
    cmpq    %rdi, %rbx
    jge     .Lp2_done

    # r14 = &D[i][0]
    movq    %rcx, %rax
    imulq   %rbx, %rax
    leaq    (%r12, %rax, 8), %r14   # r14 = &D[i][0]

    # r13 = &tmp[i][0]
    movq    %rsi, %rax
    imulq   %rbx, %rax
    leaq    (%r8, %rax, 8), %r13    # r13 = &tmp[i][0]

    # Scale D row by beta
    leaq    (%r14, %rcx, 8), %rax   # end of D row (r14 + nl*8)
.Lp2_scale_vec:
    leaq    -32(%rax), %rcx
    cmpq    %rcx, %r14
    jg      .Lp2_scale_scalar
    vmovdqu (%r14), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovdqu %ymm0, (%r14)
    addq    $32, %r14
    jmp     .Lp2_scale_vec
.Lp2_scale_scalar:
    cmpq    %r14, %rax
    je      .Lp2_scale_done
    movsd   (%r14), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, (%r14)
    addq    $8, %r14
    jmp     .Lp2_scale_scalar
.Lp2_scale_done:

    # j loop: for j in 0..nj-1
    movq    $0, %rbp          # j = 0
.Lp2_j:
    cmpq    %rsi, %rbp
    jge     .Lp2_next_i

    # v = tmp[i][j]
    # r13 points to tmp[i][0], so tmp[i][j] is at r13 + j*8
    movsd   (%r13, %rbp, 8), %xmm3   # xmm3 = tmp[i][j]
    vinsertf128 $1, %xmm3, %ymm3, %ymm3
    vshufpd   $0, %ymm3, %ymm3, %ymm3 # ymm3 = broadcast v

    # r15 = &C[j][0]
    # C is in r11. Row j is at r11 + j * nl * 8
    movq    %rcx, %rax
    imulq   %rbp, %rax
    leaq    (%r11, %rax, 8), %r15    # r15 = &C[j][0]

    # l loop: D[i][l] += v * C[j][l]
    # D row is at r14 (which was scaled, now points to end? No, r14 was advanced in scaling.
    # We need to reset r14 to &D[i][0] for the accumulation.
    movq    %r12, %r14
    movq    %rcx, %rax
    imulq   %rbx, %rax
    leaq    (%r14, %rax, 8), %r14    # r14 = &D[i][0]

    leaq    (%r15, %rcx, 8), %rax     # end of C row (r15 + nl*8)
.Lp2_l_vec:
    leaq    -32(%rax), %rcx
    cmpq    %rcx, %r15
    jg      .Lp2_l_scalar
    vmovdqu (%r15), %ymm4             # load C[j][l..l+3]
    vmulpd  %ymm3, %ymm4, %ymm4       # * v
    vmovdqu (%r14), %ymm5             # load D[i][l..l+3]
    vaddpd  %ymm5, %ymm4, %ymm5       # += 
    vmovdqu %ymm5, (%r14)             # store
    addq    $32, %r14
    addq    $32, %r15
    jmp     .Lp2_l_vec
.Lp2_l_scalar:
    cmpq    %r15, %rax
    je      .Lp2_l_done
    movsd   (%r15), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    movsd   (%r14), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm5
    movsd   %xmm5, (%r14)
    addq    $8, %r14
    addq    $8, %r15
    jmp     .Lp2_l_scalar
.Lp2_l_done:

    incq    %rbp
    jmp     .Lp2_j
.Lp2_next_i:
    incq    %rbx
    jmp     .Lp2_outer
.Lp2_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm2, .-mm2
