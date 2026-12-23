.text
.globl mm3

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Entry: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
#        stack: +8=A, +16=B, +24=F, +32=C, +40=D, +48=G

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After 6 pushes (48 bytes):
    # stack: +56=A, +64=B, +72=F, +80=C, +88=D, +96=G
    # Save sizes to avoid clobbering: save nl and nm (we'll use rcx and r8 as temps)
    # Actually, we need all sizes throughout. Let's save them all to safe stack slots.
    # Use stack slots 104-124 for ni, nj, nk, nl, nm
    movq    %rdi, 104(%rsp)   # ni
    movq    %rsi, 112(%rsp)   # nj
    movq    %rdx, 120(%rsp)   # nk
    movq    %rcx, 128(%rsp)   # nl
    movq    %r8,  136(%rsp)   # nm

    # Load all matrix pointers
    movq    56(%rsp), %r10    # A
    movq    64(%rsp), %r11    # B
    movq    72(%rsp), %r12    # F
    movq    80(%rsp), %r13    # C
    movq    88(%rsp), %r14    # D
    movq    96(%rsp), %r15    # G

    # ---- Part 1: E = A * B ----
    # E (r9) is ni x nj, A (r10) is ni x nk, B (r11) is nk x nj
    # ni = 104(%rsp), nj = 112(%rsp), nk = 120(%rsp)

    movq    112(%rsp), %r16   # r16 = nj (temp for quick access)
    movq    120(%rsp), %r17   # r17 = nk
    # r10 = nj & ~3
    movq    %r16, %r10
    andq    $-4, %r10

    # Outer loop: i = 0..ni-1
    movq    104(%rsp), %rbx   # i (will use as counter, but rbx is callee-saved, already pushed)
    # Actually, rbx was pushed, so we can use it freely.
    xorq    %rax, %rax        # i = 0 in rax? No, let's use rbx for i.
    # Let me use: rbx = i, r13 = E[i] ptr, r14 = A[i] ptr, rbp = k, r15 = B[k] ptr
    # But r15 = G. Conflict. Let me use different regs.
    
    # Let me use:
    #   rbx = i
    #   r13 = E[i] pointer
    #   r14 = A[i] pointer  
    #   rbp = k
    #   r12 = B[k] pointer (r12 was F, but we're done loading it for part 1, we need F later)
    # Actually r12 = F, we need F for part 2 output. Let me not clobber it.
    
    # Let me use:
    #   rbx = i
    #   r13 = E[i] pointer
    #   r14 = A[i] pointer
    #   rbp = k
    #   r15 = B[k] pointer  (clobber G, but we recompute G's pointer later or save it)
    #   rax = j (scalar)
    #   rcx = temp
    #   r8 = temp
    #   r10, r11 = temps (they hold A, B bases, keep them)
    
    # r10 = A base, r11 = B base
    # r9 = E base
    # r16 = nj, r17 = nk
    
    xorq    %rbx, %rbx        # i = 0
    testq   104(%rsp), 104(%rsp)  # if ni <= 0, skip (but >= 1)
    # Just check ni
    movq    104(%rsp), %rcx
    testq   %rcx, %rcx
    je      .Lp1_done

.Lp1_i_loop:
    # Compute E[i] pointer: r9 + i * nj * 8
    movq    %r16, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    leaq    (%r9,%rax), %r13  # r13 = E[i]
    
    # Compute A[i] pointer: r10 + i * nk * 8
    movq    %r17, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    leaq    (%r10,%rax), %r14 # r14 = A[i]
    
    # Zero E[i]: nj elements
    # Vector part: r10 elements (r10/4 256-bit chunks)
    movq    %r10, %rax
    sarq    $2, %rax          # rax = (nj&~3)/4
    testq   %rax, %rax
    jz      .Lp1_zero_tail
    xorq    %rcx, %rcx        # rcx = offset
    vxorpd  %ymm0, %ymm0, %ymm0
.Lp1_zero_vec:
    vmovupd %ymm0, (%r13,%rcx)
    addq    $32, %rcx
    decq    %rax
    jnz     .Lp1_zero_vec

.Lp1_zero_tail:
    # Scalar tail: nj - r10 elements
    movq    %r16, %rax
    subq    %r10, %rax        # rax = tail count
    testq   %rax, %rax
    jz      .Lp1_zero_done
    leaq    (%r13,%r10,8), %rcx  # rcx = tail pointer
    vxorpd  %xmm0, %xmm0, %xmm0
.Lp1_zero_tail_loop:
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx
    decq    %rax
    jnz     .Lp1_zero_tail_loop

.Lp1_zero_done:
    # k loop: for k = 0..nk-1
    xorq    %rbp, %rbp        # k = 0
    testq   %r17, %r17
    je      .Lp1_next_i

.Lp1_k_loop:
    # val = A[i][k]
    movsd   0(%r14,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    
    # B[k] pointer: r11 + k * nj * 8
    movq    %r16, %rax
    imulq   %rbp, %rax
    shlq    $3, %rax
    leaq    (%r11,%rax), %r15  # r15 = B[k]
    
    # Vector part: r10/4 iterations
    movq    %r10, %rax
    sarq    $2, %rax
    testq   %rax, %rax
    jz      .Lp1_k_tail
    xorq    %rcx, %rcx        # rcx = offset
.Lp1_k_vec:
    vmovupd (%r15,%rcx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%rcx), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rcx)
    addq    $32, %rcx
    decq    %rax
    jnz     .Lp1_k_vec

.Lp1_k_tail:
    # Scalar tail
    movq    %r16, %rax
    subq    %r10, %rax        # tail count
    testq   %rax, %rax
    jz      .Lp1_k_next
    leaq    (%r13,%r10,8), %rcx  # E tail
    leaq    (%r15,%r10,8), %r8   # B tail (r8 as temp)
    # xmm0 has the scalar? No, xmm0 was overwritten by vbroadcastsd? 
    # In AVX, vbroadcastsd doesn't modify the source xmm reg, but we used xmm0 as source.
    # Let me reload the scalar.
    movsd   0(%r14,%rbp,8), %xmm1
.Lp1_k_tail_loop:
    mulsd   (%r8), %xmm1
    movsd   0(%rcx), %xmm2
    addsd   %xmm1, %xmm2
    vmovsd  %xmm2, 0(%rcx)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rax
    jnz     .Lp1_k_tail_loop

.Lp1_k_next:
    addq    $1, %rbp
    cmpq    %r17, %rbp
    jl      .Lp1_k_loop

.Lp1_next_i:
    addq    $1, %rbx
    movq    104(%rsp), %rcx
    cmpq    %rbx, %rcx
    jl      .Lp1_i_loop

.Lp1_done:
    # Part 1 done. E is computed.

    # ---- Part 2: F = C * D ----
    # F (r12) is nj x nl, C (r13) is nj x nm, D (r14) is nm x nl
    # nj = 112(%rsp), nm = 136(%rsp), nl = 128(%rsp)

    movq    128(%rsp), %r16   # r16 = nl
    movq    136(%rsp), %r17   # r17 = nm
    movq    %r16, %r10
    andq    $-4, %r10         # r10 = nl & ~3

    xorq    %rbx, %rbx        # i = 0 (row index for F, range nj)
    movq    112(%rsp), %rcx   # nj
    testq   %rcx, %rcx
    je      .Lp2_done

.Lp2_i_loop:
    # F[i] pointer: r12 + i * nl * 8
    movq    %r16, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    leaq    (%r12,%rax), %r13  # r13 = F[i]  (clobbering C base, but we have r13=C... conflict!)
    
    # Oops, r13 = C base. I need a different register for F[i].
    # Let me use r15 for F[i] pointer, and keep r13 = C base.
    # But r15 = G base. Let me use rcx for F[i] pointer.
    # Actually, let me use:
    #   rbx = i
    #   r13 = C[i] pointer
    #   r14 = D base (keep)
    #   r15 = F[i] pointer
    #   rbp = k
    #   rax = temp
    #   rcx = D[k] pointer
    
    # Recompute: r13 = C[i]
    movq    %r17, %rax        # nm
    imulq   %rbx, %rax
    shlq    $3, %rax
    leaq    (%r13,%rax), %r13  # r13 = C[i]  -- wait, r13 was C base, now C[i]
    # But I lost C base. Let me save it differently.
    
    # This is getting too tangled. Let me just write a clean version with clear register assignments.
    
    # I'll use a helper macro-like approach or just be very explicit.
    
    # For Part 2, let me use:
    #   C base is at 80(%rsp), D base at 88(%rsp), F base at 72(%rsp)
    #   nj = 112(%rsp), nm = 136(%rsp), nl = 128(%rsp)
    #   rbx = i (row index for F)
    #   rbp = k (inner)
    #   r13 = C[i] pointer
    #   r14 = D base (from 88(%rsp))
    #   r15 = F[i] pointer
    #   rcx = D[k] pointer
    #   rax, r8 = temps
    
    # Let me reload C base into a temp
    movq    80(%rsp), %r11    # r11 = C base (overwriting B base, but we're done with B)
    movq    88(%rsp), %r12    # r12 = D base (overwriting F base, but we'll reload F[i] from 72(%rsp))
    
    # F base is at 72(%rsp)
    
    # Zero F[i]: nl elements
    # r15 = F[i] = 72(%rsp) + i * nl * 8
    movq    %r16, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    leaq    72(%rsp), %rcx
    leaq    (%rcx,%rax), %r15  # r15 = F[i]
    
    # Zero vector part
    movq    %r10, %rax
    sarq    $2, %rax
    testq   %rax, %rax
    jz      .Lp2_zero_tail
    xorq    %r8, %r8
    vxorpd  %ymm0, %ymm0, %ymm0
.Lp2_zero_vec:
    vmovupd %ymm0, (%r15,%r8)
    addq    $32, %r8
    decq    %rax
    jnz     .Lp2_zero_vec

.Lp2_zero_tail:
    movq    %r16, %rax
    subq    %r10, %rax
    testq   %rax, %rax
    jz      .Lp2_zero_done
    leaq    (%r15,%r10,8), %r8
    vxorpd  %xmm0, %xmm0, %xmm0
.Lp2_zero_tail_loop:
    vmovsd  %xmm0, (%r8)
    addq    $8, %r8
    decq    %rax
    jnz     .Lp2_zero_tail_loop

.Lp2_zero_done:
    # k loop: k = 0..nm-1
    xorq    %rbp, %rbp
    testq   %r17, %r17
    je      .Lp2_next_i

.Lp2_k_loop:
    # val = C[i][k]
    movsd   0(%r13,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    
    # D[k] pointer: r12 + k * nl * 8
    movq    %r16, %rax
    imulq   %rbp, %rax
    shlq    $3, %rax
    leaq    (%r12,%rax), %rcx  # rcx = D[k]
    
    # Vector part
    movq    %r10, %rax
    sarq    $2, %rax
    testq   %rax, %rax
    jz      .Lp2_k_tail
    xorq    %r8, %r8
.Lp2_k_vec:
    vmovupd (%rcx,%r8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r15,%r8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%r8)
    addq    $32, %r8
    decq    %rax
    jnz     .Lp2_k_vec

.Lp2_k_tail:
    movq    %r16, %rax
    subq    %r10, %rax
    testq   %rax, %rax
    jz      .Lp2_k_next
    leaq    (%r15,%r10,8), %r8   # F tail
    leaq    (%rcx,%r10,8), %r11  # D tail (r11 was C base, now temp)
    movsd   0(%r13,%rbp,8), %xmm1
.Lp2_k_tail_loop:
    mulsd   (%r11), %xmm1
    movsd   0(%r8), %xmm2
    addsd   %xmm1, %xmm2
    vmovsd  %xmm2, 0(%r8)
    addq    $8, %r8
    addq    $8, %r11
    decq    %rax
    jnz     .Lp2_k_tail_loop

.Lp2_k_next:
    addq    $1, %rbp
    cmpq    %r17, %rbp
    jl      .Lp2_k_loop

.Lp2_next_i:
    addq    $1, %rbx
    movq    112(%rsp), %rcx
    cmpq    %rbx, %rcx
    jl      .Lp2_i_loop

.Lp2_done:
    # Part 2 done. F is computed.

    # ---- Part 3: G = E * F ----
    # G (r15 from 96(%rsp)) is ni x nl, E (r9) is ni x nj, F (72(%rsp)) is nj x nl
    # ni = 104(%rsp), nj = 112(%rsp), nl = 128(%rsp)

    movq    128(%rsp), %r16   # r16 = nl
    movq    %r16, %r10
    andq    $-4, %r10         # r10 = nl & ~3
    movq    96(%rsp), %r15    # r15 = G base
    movq    72(%rsp), %r12    # r12 = F base
    # E base is r9
    
    xorq    %rbx, %rbx        # i = 0
    movq    104(%rsp), %rcx
    testq   %rcx, %rcx
    je      .Lp3_done

.Lp3_i_loop:
    # G[i] pointer: r15 + i * nl * 8
    movq    %r16, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    leaq    (%r15,%rax), %r13  # r13 = G[i]
    
    # E[i] pointer: r9 + i * nj * 8
    movq    112(%rsp), %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    leaq    (%r9,%rax), %r14   # r14 = E[i]
    
    # Zero G[i]: nl elements
    movq    %r10, %rax
    sarq    $2, %rax
    testq   %rax, %rax
    jz      .Lp3_zero_tail
    xorq    %rcx, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
.Lp3_zero_vec:
    vmovupd %ymm0, (%r13,%rcx)
    addq    $32, %rcx
    decq    %rax
    jnz     .Lp3_zero_vec

.Lp3_zero_tail:
    movq    %r16, %rax
    subq    %r10, %rax
    testq   %rax, %rax
    jz      .Lp3_zero_done
    leaq    (%r13,%r10,8), %rcx
    vxorpd  %xmm0, %xmm0, %xmm0
.Lp3_zero_tail_loop:
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx
    decq    %rax
    jnz     .Lp3_zero_tail_loop

.Lp3_zero_done:
    # k loop: k = 0..nj-1 (inner dim is nj)
    movq    112(%rsp), %r17   # r17 = nj (inner dim)
    xorq    %rbp, %rbp
    testq   %r17, %r17
    je      .Lp3_next_i

.Lp3_k_loop:
    # val = E[i][k]
    movsd   0(%r14,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    
    # F[k] pointer: r12 + k * nl * 8
    movq    %r16, %rax
    imulq   %rbp, %rax
    shlq    $3, %rax
    leaq    (%r12,%rax), %rcx  # rcx = F[k]
    
    # Vector part
    movq    %r10, %rax
    sarq    $2, %rax
    testq   %rax, %rax
    jz      .Lp3_k_tail
    xorq    %r8, %r8
.Lp3_k_vec:
    vmovupd (%rcx,%r8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%r8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%r8)
    addq    $32, %r8
    decq    %rax
    jnz     .Lp3_k_vec

.Lp3_k_tail:
    movq    %r16, %rax
    subq    %r10, %rax
    testq   %rax, %rax
    jz      .Lp3_k_next
    leaq    (%r13,%r10,8), %r8   # G tail
    leaq    (%rcx,%r10,8), %r11  # F tail
    movsd   0(%r14,%rbp,8), %xmm1
.Lp3_k_tail_loop:
    mulsd   (%r11), %xmm1
    movsd   0(%r8), %xmm2
    addsd   %xmm1, %xmm2
    vmovsd  %xmm2, 0(%r8)
    addq    $8, %r8
    addq    $8, %r11
    decq    %rax
    jnz     .Lp3_k_tail_loop

.Lp3_k_next:
    addq    $1, %rbp
    cmpq    %r17, %rbp
    jl      .Lp3_k_loop

.Lp3_next_i:
    addq    $1, %rbx
    movq    104(%rsp), %rcx
    cmpq    %rbx, %rcx
    jl      .Lp3_i_loop

.Lp3_done:
    # Epilogue
    vzeroupper
    addq    $48, %rsp
    ret
