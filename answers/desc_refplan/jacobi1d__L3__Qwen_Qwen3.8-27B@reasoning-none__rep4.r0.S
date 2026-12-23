    .section .rodata
.Lconst3:
    .dword 0x4008000000000000   # 3.0 as double

    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # rdi = 2 * tsteps (half-steps)
    leaq    rdi, [rdi + rdi]

    # r9 = n - 1
    leaq    r9, [rsi - 1]

    # r8 = 1 + ((n-2) & -4)
    movq    rax, rsi
    subq    rax, 2
    andq    rax, rax, -4
    leaq    r8, [rax + 1]

    # Load 3.0 into ymm2 (broadcast)
    movq    xmm2, .Lconst3(%rip)
    vpmovzxdq ymm2, xmm2          # sign-extend to 4 lanes? No, that's for integers.
    # Actually, to broadcast a double to 4 lanes in a ymm register, I can use:
    #   movsd xmm2, const
    #   vmovddup ymm2, xmm2       # this broadcasts the low 64-bit to all 4? No.
    # Actually, vmovddup broadcasts the low 128-bit to high 128-bit.
    # To get 4 copies of a 64-bit double, I need:
    #   movsd xmm2, const
    #   vpermilpd ymm2, xmm2, 0x00  # or
    #   vpshufd ymm2, xmm2, 0x00    # shuffle 32-bit, but we want 64-bit lanes
    # Best: use vpbroadcastq? No, that's for integers.
    # Actually: movsd xmm2, const; then vmovddup ymm2, xmm2 gives [d, d, d, d]? 
    # vmovddup: dst[0:63] = src[0:63], dst[64:127] = src[64:127], dst[128:191] = src[64:127], dst[192:255] = src[128:191]? No.
    # Let me think. vmovddup ymm2, xmm2: the xmm2 has [d, 0] (low double is d, high double is 0).
    # vmovddup replicates the two 64-bit lanes to 4 lanes: [d, 0, d, 0]. That's wrong.
    # 
    # Correct approach: 
    #   movsd xmm2, const
    #   vpermilpd ymm2, ymm2, 0x00  # but ymm2 high part is undefined initially.
    # Better:
    #   movsd xmm2, const
    #   vmovsd ymm3, xmm2            # not valid
    # 
    # Simplest reliable way:
    #   movsd xmm2, const
    #   vinsertf128 ymm2, ymm2, xmm2, 1  # insert xmm2 into high 128 bits of ymm2
    # Now ymm2 has [d, 0, d, 0] still because the high part of xmm2 was 0.
    # 
    # Actually, after movsd, xmm2 = [d, garbage]. 
    # Let me do:
    #   movsd xmm2, const        # xmm2[0:63] = d
    #   vmovddup xmm2, xmm2      # xmm2 = [d, d]
    #   vinsertf128 ymm2, ymm2, xmm2, 1   # ymm2 = [d, d, d, d]
    # 
    # Or even simpler, use a ymm constant. Let me just use:
    #   vmovapd ymm2, [const_ymm]  where const_ymm has 4 copies of 3.0.

    # Let me just use vcvtsi2sd with 3 and broadcast, or construct it.
    # Easiest: load the double, use vmovddup on xmm, then vinsertf128.

    movsd   xmm2, .Lconst3(%rip)
    vmovddup xmm2, xmm2
    vinsertf128 ymm2, ymm2, xmm2, 1

    .Lhalfstep_loop:
    cmpq    rdi, 0
    jle     .Ldone

    # rax = i, start at 1
    movq    rax, 1

    # Vector loop: while rax < r8
    cmpq    rax, r8
    jge     .Lscalar_loop

    .Lvec_loop:
    # src = rdx, dst = rcx, i = rax
    # addr_src_i_minus_1 = rdx + 8*i - 8
    # addr_src_i         = rdx + 8*i
    # addr_src_i_plus_1  = rdx + 8*i + 8
    # We load 4 doubles from each offset.
    # load src[i-1 .. i+2] from rdx + 8*i - 8
    # load src[i   .. i+3] from rdx + 8*i
    # load src[i+1 .. i+4] from rdx + 8*i + 8

    vmovupd ymm0, [rdx + rax*8 - 8]
    vmovupd ymm1, [rdx + rax*8]
    vmovupd ymm3, [rdx + rax*8 + 8]    # wait, I need ymm3. Let me use ymm0, ymm1, and a third.
    # I only have ymm0, ymm1 as temps per the plan, but I need 3 loads. Let me use ymm0, ymm1, ymm3.
    # Actually, let me re-read the plan: ymm0, ymm1 are temporaries. I'll use ymm0, ymm1, ymm3.

    # Let me redo:
    # ymm0 = src[i-1..i+2]
    # ymm1 = src[i..i+3]  
    # ymm3 = src[i+1..i+4]
    # sum = ymm0 + ymm1 + ymm3
    # dst[i..i+3] = sum / 3.0

    vmovupd ymm0, [rdx + rax*8 - 8]
    vmovupd ymm1, [rdx + rax*8]
    vmovupd ymm3, [rdx + rax*8 + 8]

    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm3
    vdivpd  ymm0, ymm0, ymm2

    vmovupd [rcx + rax*8], ymm0

    addq    rax, 4
    cmpq    rax, r8
    jl      .Lvec_loop

    .Lscalar_loop:
    # while rax < r9 (i.e., rax <= n-2, since r9 = n-1)
    cmpq    rax, r9
    jge     .Lend_halfstep

    .Lscalar_iter:
    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    # src = rdx, dst = rcx, i = rax
    movsd   xmm0, [rdx + rax*8 - 8]
    movsd   xmm1, [rdx + rax*8]
    movsd   xmm3, [rdx + rax*8 + 8]

    addsd   xmm0, xmm1
    addsd   xmm0, xmm3
    divsd   xmm0, .Lconst3(%rip)

    movsd   [rcx + rax*8], xmm0

    incq    rax
    cmpq    rax, r9
    jl      .Lscalar_iter

    .Lend_halfstep:
    # Swap rdx and rcx
    xchgq   rdx, rcx

    decq    rdi
    jmp     .Lhalfstep_loop

    .Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
