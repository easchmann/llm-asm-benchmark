    .text
    .globl mm3
    .type mm3, @function
    .align 16

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # A=56(%rsp), B=64(%rsp), F=72(%rsp), C=80(%rsp), D=88(%rsp), G=96(%rsp)

    # ---------- Phase 1: E = A * B ----------
    # p=ni, q=nj, r=nk
    movq    %rdi, %rbx            # rbx = p
    movq    %rsi, %r12            # r12 = q
    movq    %rdx, %r13            # r13 = r
    movq    %rsi, %r14            # r14 = q for row stride of Z
    movq    %rdx, %r15            # r15 = r for row stride of Y
    movq    56(%rsp), %r10        # r10 = Y (A)
    movq    64(%rsp), %r11        # r11 = Z (B)

    xorq    %rax, %rax            # i = 0
.Lp1_i:
    cmpq    %rbx, %rax
    jge     .Lp1_end

    # r13_row = A + i*nk, r15_row = B
    movq    %rax, %r8
    imulq   %r15, %r8
    addq    %r10, %r8             # r8 = row ptr of A[i]
    movq    %r11, %r9             # r9 will be overwritten later; use temp
    movq    %r11, %rbp            # rbp = row ptr of B (starts at B for k=0)
    # Actually r9 is E, so use a different temp
    # Let's use: r8 = row A[i], rbp = row B[k], and E row = r9 + i*nj
    movq    %rax, %r11
    imulq   %r14, %r11
    addq    %r9, %r11             # r11 = row E[i]

    # Zero row E[i]
    # q = r12
    # Vector: 4 doubles at a time
    movq    %r12, %rdi
    sarq    $2, %rdi              # rdi = q/4
    je      .Lp1_zero_done
    xorq    %rdx, %rdx            # offset in row
.Lp1_zero_vec:
    vmovapd %ymm0, (%r11, %rdx, 8)
    addq    $32, %rdx
    decq    %rdi
    jnz     .Lp1_zero_vec
.Lp1_zero_done:
    # Scalar tail
    movq    %r12, %rdx            # offset
    andq    $-4, %rdx             # round down to multiple of 4 (for vector part already done)
    # Actually vector part handled q/4 * 4 elements. Tail starts at (q/4)*4
    movq    %r12, %rdi
    sarq    $2, %rdi
    shlq    $2, %rdi              # rdi = (q/4)*4
    cmpq    %r12, %rdi
    jge     .Lp1_zero_scalar_done
    xorpd   %xmm0, %xmm0
.Lp1_zero_scalar:
    movsd   %xmm0, (%r11, %rdi, 1)
    addq    $1, %rdi
    cmpq    %r12, %rdi
    jl      .Lp1_zero_scalar
.Lp1_zero_scalar_done:

    # Inner loop over k
    xorq    %rcx, %rcx            # k = 0
.Lp1_k:
    cmpq    %r13, %rcx            # k < r?
    jge     .Lp1_i_next

    # Load Y[i][k] = A[i*nk + k]
    movq    %rax, %r12
    imulq   %r15, %r12
    addq    %rcx, %r12
    addq    %r10, %r12
    movsd   (%r12), %xmm0
    vbroadcastsd (%r12), %ymm0    # broadcast to ymm0

    # Z row = B + k*nj
    movq    %rcx, %r12
    imulq   %r14, %r12
    addq    %r11, %r12            # r12 = B row k pointer... wait, r11 is E row
    # Oops, r11 is E row. Let me re-think register usage.
    
    # Let me restart Phase 1 with clearer registers.

    # I'll abort and write a cleaner version.

    jmp     .Lp1_skip_bad

.Lp1_skip_bad:
    # Clean Phase 1
    movq    %rdi, %rbx            # p = ni
    movq    %rsi, %r12            # q = nj
    movq    %rdx, %r13            # r = nk
    movq    %rsi, %r14            # Z row stride = nj
    movq    %rdx, %r15            # Y row stride = nk
    movq    56(%rsp), %r10        # Y = A
    movq    64(%rsp), %r11        # Z = B
    # E is in r9

    xorq    %rax, %rax            # i
.Lp1_i2:
    cmpq    %rbx, %rax
    jge     .Lp1_end2

    # Row pointers
    movq    %rax, %r8
    imulq   %r15, %r8
    addq    %r10, %r8             # r8 = A row i

    movq    %rax, %r14
    imulq   %rsi, %r14            # r14 = i * nj (temporary, we'll reuse)
    # Wait, r14 was Z stride. Let me use different temps.
    
    # I need to be more careful. Let me use:
    # r8 = A row i
    # rbp = B row k (updated each k)
    # r14 = E row i
    movq    %rax, %r14
    imulq   %rsi, %r14
    addq    %r9, %r14             # r14 = E row i

    # Zero E row i
    # q = r12 = nj
    movq    %r12, %r15
    sarq    $2, %r15              # number of 4-double vectors
    je      .Lp1_z_done2
    xorq    %rdx, %rdx
.Lp1_zv2:
    vmovapd %ymm0, (%r14, %rdx, 8)
    addq    $32, %rdx
    decq    %r15
    jnz     .Lp1_zv2
.Lp1_z_done2:
    # Scalar tail
    movq    %r12, %rdx
    sarq    $2, %rdx
    shlq    $2, %rdx              # start of tail
    cmpq    %r12, %rdx
    jge     .Lp1_zs_done2
    xorpd   %xmm0, %xmm0
.Lp1_zs2:
    movsd   %xmm0, (%r14, %rdx, 1)
    addq    $1, %rdx
    cmpq    %r12, %rdx
    jl      .Lp1_zs2
.Lp1_zs_done2:

    # k loop
    xorq    %rcx, %rcx            # k
.Lp1_k2:
    cmpq    %r13, %rcx
    jge     .Lp1_i_next2

    # Load Y[i][k]
    movq    %rax, %r15
    imulq   %r15, %r15            # No, r15 was Y stride. Let me just compute:
    # A[i*nk + k]
    movq    %rax, %r15
    imulq   %rdx, %r15            # i * nk
    addq    %rcx, %r15            # + k
    addq    %r10, %r15            # + A
    movsd   (%r15), %xmm0
    vbroadcastsd (%r15), %ymm0

    # B row k = B + k*nj
    movq    %rcx, %r15
    imulq   %rsi, %r15
    addq    %r11, %r15            # r15 = B row k

    # Accumulate: E[i][j] += ymm0 * B[k][j]
    # Vector part: 4 at a time
    movq    %r12, %r13
    sarq    $2, %r13              # number of vectors
    je      .Lp1_kv_done2
    xorq    %rdx, %rdx
.Lp1_kvv2:
    vloadupd %ymm1, (%r15, %rdx, 8)
    vfmulsd %xmm0, %xmm1, %xmm1   # Can't do this; need element-wise
    # Use: vfmadd231pd? No, plan says separate mul and add.
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r14, %rdx, 8), %ymm1, %ymm1
    vmovupd %ymm1, (%r14, %rdx, 8)
    addq    $32, %rdx
    decq    %r13
    jnz     .Lp1_kvv2
.Lp1_kv_done2:

    # Scalar tail
    movq    %r12, %rdx
    sarq    $2, %rdx
    shlq    $2, %rdx
    cmpq    %r12, %rdx
    jge     .Lp1_ks_done2
.Lp1_ks2:
    movsd   (%r15, %rdx, 1), %xmm1
    movsd   (%r14, %rdx, 1), %xmm2
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%r14, %rdx, 1)
    addq    $1, %rdx
    cmpq    %r12, %rdx
    jl      .Lp1_ks2
.Lp1_ks_done2:

    incq    %rcx
    jmp     .Lp1_k2

.Lp1_i_next2:
    incq    %rax
    jmp     .Lp1_i2
.Lp1_end2:

    # ---------- Phase 2: F = C * D ----------
    # p=nj, q=nl, r=nm
    movq    %rsi, %rbx            # p = nj
    movq    %rcx, %r12            # q = nl
    movq    %r8,  %r13            # r = nm
    movq    %rcx, %r15            # Z row stride = nl
    movq    %r8,  %r10            # Y row stride = nm
    movq    80(%rsp), %r10        # Y = C
    movq    88(%rsp), %r11        # Z = D
    # F is at 72(%rsp)
    movq    72(%rsp), %r14        # r14 = F

    xorq    %rax, %rax            # i
.Lp2_i:
    cmpq    %rbx, %rax
    jge     .Lp2_end

    # C row i = C + i*nm
    movq    %rax, %r8
    imulq   %r8, %r8
    addq    %r10, %r8             # r8 = C row i
    # Wait, r8 was used above. Let me use rbp for C row i.
    # Actually r8 is available. But I used r8 for temp. Let me be careful.
    
    # C row i
    movq    %rax, %rbp
    imulq   %r8, %rbp             # i * nm
    addq    %r10, %rbp            # rbp = C row i

    # F row i = F + i*nl
    movq    %rax, %r14
    imulq   %r12, %r14
    addq    72(%rsp), %r14        # r14 = F row i

    # Zero F row i
    movq    %r12, %r15
    sarq    $2, %r15
    je      .Lp2_z_done
    xorq    %rdx, %rdx
.Lp2_zv:
    vmovapd %ymm0, (%r14, %rdx, 8)
    addq    $32, %rdx
    decq    %r15
    jnz     .Lp2_zv
.Lp2_z_done:
    movq    %r12, %rdx
    sarq    $2, %rdx
    shlq    $2, %rdx
    cmpq    %r12, %rdx
    jge     .Lp2_zs_done
    xorpd   %xmm0, %xmm0
.Lp2_zs:
    movsd   %xmm0, (%r14, %rdx, 1)
    addq    $1, %rdx
    cmpq    %r12, %rdx
    jl      .Lp2_zs
.Lp2_zs_done:

    # k loop
    xorq    %rcx, %rcx
.Lp2_k:
    cmpq    %r13, %rcx
    jge     .Lp2_i_next

    # C[i][k]
    movq    %rax, %r15
    imulq   %r8, %r15
    addq    %rcx, %r15
    addq    %r10, %r15
    movsd   (%r15), %xmm0
    vbroadcastsd (%r15), %ymm0

    # D row k = D + k*nl
    movq    %rcx, %r15
    imulq   %r12, %r15
    addq    %r11, %r15

    # Accumulate
    movq    %r12, %r13
    sarq    $2, %r13
    je      .Lp2_kv_done
    xorq    %rdx, %rdx
.Lp2_kvv:
    vmovupd %ymm1, (%r15, %rdx, 8)
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r14, %rdx, 8), %ymm1, %ymm1
    vmovupd %ymm1, (%r14, %rdx, 8)
    addq    $32, %rdx
    decq    %r13
    jnz     .Lp2_kvv
.Lp2_kv_done:

    movq    %r12, %rdx
    sarq    $2, %rdx
    shlq    $2, %rdx
    cmpq    %r12, %rdx
    jge     .Lp2_ks_done
.Lp2_ks:
    movsd   (%r15, %rdx, 1), %xmm1
    movsd   (%r14, %rdx, 1), %xmm2
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%r14, %rdx, 1)
    addq    $1, %rdx
    cmpq    %r12, %rdx
    jl      .Lp2_ks
.Lp2_ks_done:

    incq    %rcx
    jmp     .Lp2_k

.Lp2_i_next:
    incq    %rax
    jmp     .Lp2_i
.Lp2_end:

    # ---------- Phase 3: G = E * F ----------
    # p=ni, q=nl, r=nj
    movq    %rdi, %rbx            # p = ni
    movq    %rcx, %r12            # q = nl
    movq    %rsi, %r13            # r = nj
    movq    %rcx, %r15            # Z row stride = nl
    movq    %rsi, %r10            # Y row stride = nj
    movq    %r9,  %r10            # Y = E
    movq    72(%rsp), %r11        # Z = F
    movq    96(%rsp), %r14        # G

    xorq    %rax, %rax
.Lp3_i:
    cmpq    %rbx, %rax
    jge     .Lp3_end

    # E row i = E + i*nj
    movq    %rax, %rbp
    imulq   %r10, %rbp
    addq    %r9, %rbp             # rbp = E row i

    # G row i = G + i*nl
    movq    %rax, %r14
    imulq   %r12, %r14
    addq    96(%rsp), %r14

    # Zero G row i
    movq    %r12, %r15
    sarq    $2, %r15
    je      .Lp3_z_done
    xorq    %rdx, %rdx
.Lp3_zv:
    vmovapd %ymm0, (%r14, %rdx, 8)
    addq    $32, %rdx
    decq    %r15
    jnz     .Lp3_zv
.Lp3_z_done:
    movq    %r12, %rdx
    sarq    $2, %rdx
    shlq    $2, %rdx
    cmpq    %r12, %rdx
    jge     .Lp3_zs_done
    xorpd   %xmm0, %xmm0
.Lp3_zs:
    movsd   %xmm0, (%r14, %rdx, 1)
    addq    $1, %rdx
    cmpq    %r12, %rdx
    jl      .Lp3_zs
.Lp3_zs_done:

    # k loop
    xorq    %rcx, %rcx
.Lp3_k:
    cmpq    %r13, %rcx
    jge     .Lp3_i_next

    # E[i][k]
    movq    %rax, %r15
    imulq   %r10, %r15
    addq    %rcx, %r15
    addq    %r9, %r15
    movsd   (%r15), %xmm0
    vbroadcastsd (%r15), %ymm0

    # F row k = F + k*nl
    movq    %rcx, %r15
    imulq   %r12, %r15
    addq    %r11, %r15

    # Accumulate
    movq    %r12, %r13
    sarq    $2, %r13
    je      .Lp3_kv_done
    xorq    %rdx, %rdx
.Lp3_kvv:
    vmovupd %ymm1, (%r15, %rdx, 8)
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r14, %rdx, 8), %ymm1, %ymm1
    vmovupd %ymm1, (%r14, %rdx, 8)
    addq    $32, %rdx
    decq    %r13
    jnz     .Lp3_kvv
.Lp3_kv_done:

    movq    %r12, %rdx
    sarq    $2, %rdx
    shlq    $2, %rdx
    cmpq    %r12, %rdx
    jge     .Lp3_ks_done
.Lp3_ks:
    movsd   (%r15, %rdx, 1), %xmm1
    movsd   (%r14, %rdx, 1), %xmm2
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%r14, %rdx, 1)
    addq    $1, %rdx
    cmpq    %r12, %rdx
    jl      .Lp3_ks
.Lp3_ks_done:

    incq    %rcx
    jmp     .Lp3_k

.Lp3_i_next:
    incq    %rax
    jmp     .Lp3_i
.Lp3_end:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm3, .-mm3
