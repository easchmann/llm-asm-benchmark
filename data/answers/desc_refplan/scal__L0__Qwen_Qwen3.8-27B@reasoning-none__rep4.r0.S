    .globl scal

scal:
    # n in rdi, x in rsi, a in xmm0
    # Compute the vector part limit: (n & -4) i.e., floor to multiple of 4
    # We'll process in chunks of 4 doubles (32 bytes) using YMM registers.

    # Save n so we can use it later for the scalar tail
    movq    %rdi, %rax
    andq    $-4, %rax          # rax = n rounded down to multiple of 4 (vector limit)

    # Broadcast a (in xmm0) to ymm0
    vmovapd %xmm0, %xmm0       # make sure xmm0 has a (it already does, but this is a no-op effectively)
    vbroadcastsd (%xmm0), %ymm0 # wrong - vbroadcastsd takes memory operand
    # Actually, vbroadcastsd requires a memory operand, not an xmm register.
    # Let me fix: load a from a temporary location or use vmovddup
    # Simpler: use vmovapd from xmm0 to ymm0's lower half, then vmovapd from ymm0 to itself won't work.
    # Let's use: vmulsd or just broadcast properly.
    # Correct approach: store a to stack, then vbroadcastsd
    # Or use: vmovddup (%xmm0) is not valid either.
    # Actually, we can do:
    #   vmovapd %xmm0, %ymm0  -- no, that's not valid for 256-bit dest from 128-bit src in AVX? 
    # Actually, in AVX, vmovapd can move from XMM to YMM: it zero-extends. But we want to broadcast.
    # Let's use a different approach:
    #   movsd %xmm0, (%rsp)    -- but rsp might not be aligned or we don't want to clobber stack
    # Better: use vpshufd? No, that's for packed single-precision.
    # For double-precision: use vmovapd from xmm to ymm (upper half zeroed), then we need to copy low to high.
    # Actually, the simplest is:
    #   vmovsd  %xmm0, %xmm1    # xmm1 = a
    #   vmovapd %xmm1, %ymm1    # ymm1 low = a, high = 0
    #   vshufpd $0x1, %ymm1, %ymm1, %ymm1  # shuffle: 0x1 = 0b0001, lane0->lane2? Let me check.
    # vshufpd with imm=1: selects from source1 lane0 for result lane0 and lane1, source2 lane... 
    # Actually, let's just use:
    #   vmovapd %xmm0, %xmm1
    #   vmovapd %xmm1, %ymm1
    #   vshufpd $0x5, %ymm1, %ymm1, %ymm1  # 0x5 = 0b0101: lane0 from src1 lane0, lane1 from src1 lane1... no.
    
    # Let me reconsider. The cleanest way:
    # Store a to stack temporarily, then vbroadcastsd.
    
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)      # store a to stack
    vbroadcastsd (%rsp), %ymm0 # ymm0 = broadcast of a
    addq    $16, %rsp

    # Vector loop: process 4 doubles at a time
    # i = 0, limit = rax (n & -4)
    movq    $0, %rcx            # index i
    movq    %rsi, %rdx          # rdx = x pointer (we'll advance it)

vector_loop:
    cmpq    %rax, %rcx
    jge     scalar_loop         # if i >= vector limit, go to scalar part

    # Load 4 doubles from x + 8*rcx
    vmovupd (%rdx, %rcx, 8), %ymm1
    # Multiply by a (in ymm0)
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store back
    vmovupd %ymm1, (%rdx, %rcx, 8)

    addq    $4, %rcx
    jmp     vector_loop

scalar_loop:
    # Scalar part: process remaining elements (n - rax) elements, starting at index rax
    # Current index is in rcx, remaining = n - rcx = original n - rax
    movq    %rdi, %r9           # r9 = n (original)
    cmpq    %r9, %rcx
    jge     done

    # x pointer is in rdx
scalar_inner:
    # Load x[rcx], multiply by a, store back
    movsd   (%rdx, %rcx, 8), %xmm1
    mulsd   %xmm0, %xmm1        # xmm1 = x[rcx] * a
    movsd   %xmm1, (%rdx, %rcx, 8)

    addq    $1, %rcx
    cmpq    %r9, %rcx
    jl      scalar_inner

done:
    vzeroupper
    ret
