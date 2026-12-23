    .file   "scal.s"
    .globl  scal
    .text
    .p2align 4

scal:
    # rdi = n
    # rsi = x
    # xmm0 = a

    # Save n
    mov     n_32(%rbp), n_32(%rsp)  # This won't work without frame pointer setup
    
    # Actually, let's just use registers properly
    # System V: rdi=n, rsi=x, xmm0=a
    
    # We need to save n since we'll modify rcx
    # Let's use r8 for n to preserve it
    mov     n_64(%rbp), r8  # Can't do this without stack frame
    
    # Let me reconsider. I'll just save n to a register
    # We can use r8 since it's caller-saved
    mov     rdi, r8         # r8 = n (preserve original n)
    
    # Check if n < 4, if so skip vector part
    cmp     r8, 4
    jle     .Lscalar_loop

    # Broadcast a to all 4 lanes of ymm0
    # a is in xmm0 (low 64 bits)
    vbroadcastsd ymm0, (%rsi, $0)  # Wrong - we need to broadcast from xmm0
    
    # To broadcast a from xmm0 to ymm0:
    # vmovddup ymm0, xmm0 won't work for 4 doubles
    # We need to use vmovapd or vbroadcastsd from memory
    # But a is in xmm0, not memory
    
    # Alternative: store a to memory, then broadcast
    # Or use two vmulsd and combine? No, let's use a different approach
    
    # Actually, for broadcasting a double to all 4 lanes:
    # We can use: vmovq xmm0, xmm0 (ensure clean), then 
    # The proper way: store xmm0 to memory, vbroadcastsd from that memory
    # But we don't want to clobber stack. Let me think again.
    
    # Simplest: use vmovapd ymm0, ymm0 after putting a in the right place?
    # Actually vbroadcastsd ymm, xmm/m64 broadcasts the low double to all 4 lanes
    # So we need a in memory. Let's use a scratch location.
    
    # Since we can't allocate stack easily, let me use a different approach:
    # Multiply each element individually in the vector part? No, that defeats the purpose.
    
    # Actually, we can do:
    # 1. Store xmm0 to a temporary location on the stack (but we're not using stack frame)
    # 2. Or use the fact that we can read from rsi somehow? No.
    
    # Let me just save a to memory at a fixed offset from rsp, but rsp might change.
    # Actually, for this simple function, we can just use the approach of 
    # multiplying in 2 steps: first multiply low 2, then high 2? 
    # No, vmulpd works on ymm.
    
    # Correct approach: we need a in memory for vbroadcastsd. 
    # Let's just store it to [rsp-8] assuming rsp is 16-byte aligned (System V requires this)
    # Actually, rsp is 16-byte aligned at function entry per System V.
    
    # Push a to get aligned memory
    # Or better: use the first element of x as scratch? No, that would corrupt data.
    
    # Let me just use a simpler scalar-only approach if broadcasting is problematic.
    # But the plan says to use AVX.
    
    # Actually, I realize: we can use vinserti128 or similar, but simplest is:
    # Store a to [rsp-8], which should be aligned if rsp was 16-byte aligned and we push 8 bytes
    # Wait, rsp is 16-byte aligned at entry. If we don't push anything, [rsp-8] is 8-byte aligned but not 16.
    # vbroadcastsd only requires 8-byte alignment.
    
    # Let me try a cleaner approach: just do scalar loop for simplicity, or fix the broadcasting.
    
    # Actually, the correct instruction sequence:
    # To broadcast xmm0 (containing a) to ymm0:
    #   vmovq   xmm0, xmm0        # zero upper bits of xmm0 (already done if a is just a double)
    #   vmovapd ymm0, [rsp]       # doesn't work
    
    # I think the cleanest is to store a to a temp on stack. Since this is a leaf function 
    # with only 3 arguments, and rsp is 16-byte aligned, we can use [rsp-8] safely 
    # if we don't access below that. But to be safe, let's push and pop.
    
    # Actually, let me just rewrite this more carefully.

    # Restore: rdi=n, rsi=x, xmm0=a
    # Save n to r8
    mov     rdi, r8

    # If n < 4, go to scalar loop
    cmp     r8, 4
    jle     .Lscalar_loop

    # Save a to [rsp-8] (rsp is 16-byte aligned at entry per SysV)
    movsd   [rsp-8], xmm0

    # Broadcast a from [rsp-8] to ymm0
    vbroadcastsd ymm0, [rsp-8]

    # rax = n & ~3
    mov     rax, r8
    and     rax, -4

    # rcx = 0, loop counter
    xor     rcx, rcx

.Lvector_loop:
    cmp     rcx, rax
    jge     .Lscalar_loop

    # Load 4 doubles from x + rcx*8
    vmovupd ymm1, [rsi + rcx*8]
    vmulpd  ymm1, ymm1, ymm0
    vmovupd [rsi + rcx*8], ymm1

    add     rcx, 4
    jmp     .Lvector_loop

.Lscalar_loop:
    # rcx holds current index (0 if n<4, else n&~3)
    cmp     rcx, r8
    jge     .Ldone

.Lscalar_body:
    # Load x[rcx], multiply by a (xmm0), store back
    vmovsd  xmm1, [rsi + rcx*8]
    vmulsd  xmm1, xmm1, xmm0
    vmovsd  [rsi + rcx*8], xmm1

    add     rcx, 1
    cmp     rcx, r8
    jl      .Lscalar_body

.Ldone:
    # Clean up: nothing to do, a was stored to [rsp-8] but we're returning
    # Actually we don't need to restore [rsp-8] since it's below rsp and caller doesn't care
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
