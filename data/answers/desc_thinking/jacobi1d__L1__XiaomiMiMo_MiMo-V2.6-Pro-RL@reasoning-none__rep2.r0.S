    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    pushq %rbp
    movq %rsp, %rbp

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B

    cmp $3, %rsi
    jl .Lend           # n < 3, nothing to do (though n >= 3 guaranteed)

    # num interior points = n - 2
    movq %rsi, %r8
    subq $2, %r8       # r8 = n-2

    # Loop counter for tsteps
    movq %rdi, %r9     # r9 = tsteps

.Ltime_loop:
    # For the sweep we process i = 1 .. n-2
    # We will use a loop that keeps a mask of "active" lanes which shrinks
    # near the end. Strings approach: main vectorized loop while >= 4 points remain.

    movq $1, %r10      # i = 1
    movq %rsi, %r11    # r11 = n (limit)
    subq $1, %r11      # r11 = n-1 (stop index for i is n-2, so loop while i <= n-3)

    # Main vector loop: while i + 4 <= n-1, i.e. i <= n-5
    movq %rsi, %rax
    subq $5, %rax      # rax = n-5 (last i for which i+3 <= n-2)

    # scalar cleanup count: number of interior points = n-2
    # If rax (n-5) < 1, skip main loop.

    # --- First sweep: B[i] = (A[i-1]+A[i]+A[i+1])/3 ---

    movq $1, %r10
.Lb_vec_loop:
    cmpq %rax, %r10
    jg .Lb_scalar

    # Load A[i-1..i+2] overlapping 3-vector loads into 4 lanes.
    # Lane j corresponds to i+j:
    #   need A[i+j-1], A[i+j], A[i+j+1]
    # We load 32 bytes at &A[i-1] and handle lanes.

    vmovupd -8(%rdx, %r10, 8), %ymm0   # A[i-1], A[i], A[i+1], A[i+2]  (4 doubles)
    vmovupd  -8+32(%rdx, %r10, 8), %ymm1 # A[i+3], A[i+4], A[i+5], A[i+6]  (next 4)

    # Want per-lane: A[i-1+j] + A[i+j] + A[i+j+1]
    # ymm0 lanes: L0=A[i-1], L1=A[i], L2=A[i+1], L3=A[i+2]
    # Consume shifts of ymm0: unnaturally, need ymm0, and ymm1, and one extra double at A[i+6].

    # Rename:
    # ymm0 = a0,a1,a2,a3  where a_j = A[i-1+j]
    # Then for lanes 0..3 we need a_j + a_{j+1} + a_{j+2}
    # We can build a2 = a0 + a3 with shifts:

    # shifted by 1 lane: a1,a2,a3,X
    vpermilpd $0x5, %ymm0, %ymm2    # pairwise swap within 128-bit halves? That's for pd pair swap; wrong.

    # Better: use vpermpd with immediate to rearrange lanes.
    # Actually we need shift-left-by-one-lane (dropping L0 and pulling in a4 = A[i+3]).
    # Build vector V = [a0,a1,a2,a3] and W = [a1,a2,a3,a4] and X = [a2,a3,a4,a5].
    # a4 and a5 come from ymm1 lanes 0 and 1.

    # Use vpermpd to make shifted vectors. Simpler: extract using shuffles across ymm0/ymm1.

    # Construct W = [a1,a2,a3, a4] using vperm2f128 to glue halves, then shuffle.
    # ymm0 = [a0,a1 | a2,a3]
    # ymm1 = [a4,a5 | a6,a7] (a4=A[i+3], a5=A[i+4], a6=A[i+5], a7=A[i+6])

    # Simplest is to use 16-byte align + vshufpd to rotate, but we need across lanes.
    # Let's use vpermq to build W and X.

    # vpermq imm8: each 64-bit element chosen from source with index = imm
    # W selector: want W = [a1,a2,a3,a4] = source [1,2,3, ?]. a4 is in ymm1 lane0.
    # We can't cross vectors in one vpermq. Use vperm2f128 to combine, but let's first build ymm0 and ymm1 into one big
    # 8-lane array — we have 8 lanes total = array a0..a7.

    # Alternative: use two loads and then blend/shuffle. Let's construct:
    # ymm3 = [a0,a1,a2,a3], ymm4 = [a4,a5,a6,a7]  -> already have as ymm0 and ymm1.
    # We need to compute s_j = a_j + a_{j+1} + a_{j+2} for j=0..3.
    # = a_j + (shift1)_j + (shift2)_j

    # Build shift1 = [a1,a2,a3,a4]:
    vextractf128 $0x0, %ymm1, %xmm5       # xmm5 = [a4,a5]
    vextractf128 $0x1, %ymm0, %xmm6       # xmm6 = [a2,a3]
    # Want W = [a1,a2,a3,a4] = give me top two of first half (a2,a3) -> not directly.
    # Let's build W directly by vunpcklpd of [a1,a3] and [a2,a4], plus shuffle:
    # Actually easier: permute ymm0 lanes to [a1,a2,a3,a3] and ymm1 to [_,[a4],_,_] then blend.

    # Use vpermq on ymm0 to get [a1,a2,a3,a3] => imm: lanes [1,2,3,3] -> imm8 = 0b1111_1101_... wait encoding:
    # vpermq $imm8, src, dst. For dst lane j, pick src lane (imm8 >> 2j) & 3.
    # We want dst lanes: lane0 <- src1, lane1 <- src2, lane2 <- src3, lane3 <- src3 (dummy).
    # imm8 bits: lane0 = 1 => bits1:0 = 01; lane1 = 2 => bits3:2 = 10; lane2 = 3 => bits5:4 = 11; lane3 = 3 => bits7:6 = 11
    # imm8 = 0b11_11_10_01 = 0xF9.
    vpermq $0xF9, %ymm0, %ymm7   # [a1,a2,a3,a3]
    # Build ymm8 = [?,?,?,a4] : permute ymm1 with lane0.
    # Want lane3 <- src0, others anything (use 0). imm8: lane0 = 0, lane1 = 0, lane2 = 0, lane3 = 0? That gives [a4,a4,a4,a4].
    # Simpler: use vmovddup / insert. Let's just do:
    vpermq $0x00, %ymm1, %ymm8   # [a4,a4,a4,a4]
    # Replace lane3 in ymm7 with a4 from ymm8. Use blend $0x8.
    vblendpd $0x8, %ymm8, %ymm7, %ymm7  # [a1,a2,a3,a4]

    # Build shift2 = [a2,a3,a4,a5]:
    vpermq $0xFA, %ymm0, %ymm9   # lanes: 2,3,3,3 -> let's compute: lane0=2 -> bits1:0=10; lane1=3 -> bits3:2=11; lane2=3 -> bits5:4=11; lane3=3 -> bits7:6=11 => 0b11111110 = 0xFE
    # Let me recompute: want dst = [a2,a3,a3,a3] first then blend lane2 and lane3 with a4, a5.
    # dst lane0 <- src2, lane1 <- src3, lane2 <- src3, lane3 <- src3.
    # imm8: lane0 = 2: bits1:0 = 10; lane1 = 3: bits3:2 = 11; lane2 = 3: bits5:4 = 11; lane3 = 3: bits7:6 = 11
    # = 0b11111110 = 0xFE.
    vpermq $0xFE, %ymm0, %ymm9   # [a2,a3,a3,a3]
    # ymm10 = [a4,a4,a4,a4] (from ymm8) and [a5,a5,a5,a5]:
    vpermq $0x55, %ymm1, %ymm10  # lane1 of ymm1 => a5 in all lanes. imm8: lane j = 1 => bits1:0=01, bits3:2=01, bits5:4=01, bits7:6=01 = 0x55.
    vblendpd $0xC, %ymm8, %ymm9, %ymm9   # lanes 2,3 replaced with a4 (since ymm8 = a4). Lane2=a4, Lane3=a4 -> we need lane3=a5.
    # Fix lane3 with ymm10.
    # Let's redo: build manually using two blends.
    # Start over for shift2: ymm9 = [a2,a3,a3,a3] from vpermq 0xFE on ymm0.
    # Replace lane2 with a4 and lane3 with a5.
    vblendpd $0x4, %ymm8, %ymm9, %ymm9   # lane2 <- a4
    vblendpd $0x8, %ymm10, %ymm9, %ymm9  # lane3 <- a5

    # Sum:
    vaddpd %ymm7, %ymm0, %ymm0
    vaddpd %ymm9, %ymm0, %ymm0

    # Count = 3 => multiply by (1/3). Use multiply by precision constant.
    # Compute 1/3 exactly? A[i]/3 cannot be represented exactly.
    # Instead of /3 we need exact (a+b+c)/3 as double? The reference C code likely does (A[i-1]+A[i]+A[i+1])/3
    # which in C with -ffast-math or strict IEEE computes as double division by 3.0 (nearest double).
    # We should do divide by 3.0 to match. Use vdivpd with ymm constant [3,3,3,3].

    vmovapd .Lthree(%rip), %ymm1
    vdivpd %ymm1, %ymm0, %ymm0

    vmovupd %ymm0, (%rcx, %r10, 8)   # store to B[i..i+3]

    addq $4, %r10
    jmp .Lb_vec_loop

.Lb_scalar:
    cmpq %r11, %r10
    jg .Lb_scalar_done    # i > n-2
.Lb_scalar_loop:
    # B[i] = (A[i-1]+A[i]+A[i+1])/3
    movsd -8(%rdx, %r10, 8), %xmm0
    addsd 0(%rdx, %r10, 8), %xmm0
    addsd 8(%rdx, %r10, 8), %xmm0
    divsd .Lthree_scalar(%rip), %xmm0
    movsd %xmm0, (%rcx, %r10, 8)
    incq %r10
    cmpq %r11, %r10
    jle .Lb_scalar_loop
.Lb_scalar_done:
    # --- Second sweep: A[i] = (B[i-1]+B[i]+B[i+1])/3 ---
    movq $1, %r10
.La_vec_loop:
    cmpq %rax, %r10
    jg .La_scalar

    vmovupd -8(%rcx, %r10, 8), %ymm0
    vmovupd -8+32(%rcx, %r10, 8), %ymm1

    # Build W = [b1,b2,b3,b4] and X = [b2,b3,b4,b5] where b_j = B[i-1+j]
    vpermq $0xF9, %ymm0, %ymm7   # [b1,b2,b3,b3]
    vpermq $0x00, %ymm1, %ymm8   # [b4,b4,b4,b4]
    vblendpd $0x8, %ymm8, %ymm7, %ymm7  # [b1,b2,b3,b4]

    vpermq $0xFE, %ymm0, %ymm9   # [b2,b3,b3,b3]
    vpermq $0x55, %ymm1, %ymm10  # [b5,b5,b5,b5]
    vblendpd $0x4, %ymm8, %ymm9, %ymm9
    vblendpd $0x8, %ymm10, %ymm9, %ymm9  # [b2,b3,b4,b5]

    vaddpd %ymm7, %ymm0, %ymm0
    vaddpd %ymm9, %ymm0, %ymm0

    vmovapd .Lthree(%rip), %ymm1
    vdivpd %ymm1, %ymm0, %ymm0

    vmovupd %ymm0, (%rdx, %r10, 8)

    addq $4, %r10
    jmp .La_vec_loop

.La_scalar:
    cmpq %r11, %r10
    jg .La_scalar_done
.La_scalar_loop:
    movsd -8(%rcx, %r10, 8), %xmm0
    addsd 0(%rcx, %r10, 8), %xmm0
    addsd 8(%rcx, %r10, 8), %xmm0
    divsd .Lthree_scalar(%rip), %xmm0
    movsd %xmm0, (%rdx, %r10, 8)
    incq %r10
    cmpq %r11, %r10
    jle .La_scalar_loop
.La_scalar_done:

    decq %r9
    jnz .Ltime_loop

.Lend:
    popq %rbp
    ret

    .section .rodata
    .align 32
.Lthree:
    .double 3.0, 3.0, 3.0, 3.0
.Lthree_scalar:
    .double 3.0
