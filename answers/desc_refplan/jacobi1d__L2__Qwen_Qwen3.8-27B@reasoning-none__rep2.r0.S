# .text
    .text
    .globl jacobi1d
    .type  jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B

jacobi1d:
    # Compute number of half-steps: 2 * tsteps
    lea    rdi, [rdi + rdi]          # rdi = 2 * tsteps

    # r8 = 1 + ((n - 2) & -4)  = end of vector region for interior index i
    # i starts at 1, vector part runs while i < r8, step 4
    # Interior indices: 1 .. n-2, count = n-2
    # We want to process in groups of 4 starting at i=1.
    # Number of full groups of 4 = (n-2) / 4 (floor)
    # Vector part covers i = 1, 2, 3, 4, ..., 1+4*k-1 where 4*k <= n-2
    # So last vector i = 1 + 4*k - 1 = 4k, where 4k <= n-2, i.e., k = (n-2)/4 floor
    # End of vector region (exclusive) = 1 + 4 * ((n-2)/4 floor)
    # But we can compute: r8 = 1 + ((n-2) & ~3) = 1 + ((n-2) & -4)
    
    mov    r8, rsi                   # r8 = n
    lea    r8, [r8 - 2]             # r8 = n - 2
    and    r8, r8, -4               # r8 = (n-2) & -4
    add    r8, r8, 1                # r8 = 1 + ((n-2) & -4)
    
    # r9 = n - 1 (end of interior, exclusive bound for scalar loop)
    lea    r9, [rsi - 1]            # r9 = n - 1
    
    # Load constant 3.0 into ymm2
    movapd ymm2, [rel .Lconst_3.0]
    
    # Outer loop over half-steps
.Lhalf_step:
    cmp    rdi, 0
    jle    .Ldone
    
    # Source = rdx, Destination = rcx
    # Vector part: i from 1 while i < r8, step 4
    mov    rax, 1                    # i = 1
    cmp    rax, r8
    jae    .Lvec_done
    
.Lvec_loop:
    # src base = rdx, i = rax
    # Load src[i-1 .. i+2]: address = rdx + 8*(i-1) = rdx + 8*i - 8
    # Load src[i   .. i+3]: address = rdx + 8*i
    # Load src[i+1 .. i+4]: address = rdx + 8*i + 8
    # Result: dst[i .. i+3] = address rcx + 8*i
    
    lea    rax_tmp, [rax * 8]       # rax_tmp = 8*i (we'll use a temp register)
    # Actually, let me use different registers. rax holds i.
    # I need 8*i. Let me compute it.
    # But I can't easily multiply without clobbering. Let me restructure.
    # I'll use the fact that I can compute offsets.
    
    # Let me redo: use a loop where I track the pointer offsets directly.
    # Alternative: keep a pointer to src[i-1] and dst[i], increment by 32 bytes each iteration.
    # For i=1: src[i-1] = src[0], dst[i] = dst[1]
    # Each iteration: advance both by 4 doubles = 32 bytes.
    
    # Let me restructure the vector loop to use pointer arithmetic.
    # src_ptr starts at rdx (src[0]), but we need src[i-1] where i=1, so src_ptr = rdx + 0*8? 
    # Actually src[i-1] for i=1 is src[0]. For next i=5, src[i-1]=src[4]. So src_ptr advances by 4*8=32 each time.
    # dst_ptr starts at rcx + 8 (dst[1] for i=1). Advances by 32 each time.
    
    # Let me restart with this approach:
    # Actually I already have rax = 1, r8 is the end. Let me just compute offsets with lea/mov.
    
    # For the vector loop, let me use a different approach with pointers:
    # I'll set up separate pointer registers. But I'm using all GPRs.
    # Let me just do the arithmetic inline.
    
    # 8*i: use rax, but I need to preserve i for the increment. Let me use a scratch.
    # I can use r10, r11 as scratch (caller-saved).
    
    # Actually, let me just restructure. I'll use r10 for the source pointer and r11 for dest pointer in the vector loop.
    
    # But I need to restructure the loop setup. Let me scrap the current approach and redo.
    
    # Let me rewrite more carefully.

    # I'll jump to a cleaner implementation. Let me reorganize.

    # Actually, let me just compute the offsets using the current rax (i).
    # 8*i - 8 for first load
    # 8*i for second load  
    # 8*i + 8 for third load
    # 8*i for store destination
    
    # I can compute 8*i in one register and use lea for the others.
    
    # Let me use: mov r10, rax ; shl r10, 3  => r10 = 8*i
    # Then lea r11, [rdx + r10 - 8]  => src[i-1..i+2]
    #       lea r12, [rdx + r10]     => src[i..i+3]  -- wait, I don't have r12 free? 
    # Actually r12 is caller-saved on x86-64 System V? No:
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11
    # Callee-saved: rbx, rbp, r12-r15
    # So r12, r13, r14, r15 are callee-saved. I shouldn't clobber them without saving.
    # So I can only use rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11 as scratch.
    
    # I already have: rdi=half_steps, rsi=n, rdx=src, rcx=dst, rax=i, r8=vec_end, r9=scalar_end
    # Free: r10, r11
    
    # 8*i: 
    # I'll compute it in r10.
    mov    r10, rax
    shl    r10, 3                    # r10 = 8*i
    
    # Load three vectors
    vmovupd ymm0, [rdx + r10 - 8]   # src[i-1 .. i+2]
    vmovupd ymm1, [rdx + r10]       # src[i .. i+3]
    # Third: src[i+1 .. i+4] at rdx + 8*i + 8
    vmovupd ymm3, [rdx + r10 + 8]   # src[i+1 .. i+4]
    
    # Sum: ymm0 + ymm1 + ymm3
    vaddpd ymm0, ymm0, ymm1
    vaddpd ymm0, ymm0, ymm3
    
    # Divide by 3.0
    vdivpd ymm0, ymm0, ymm2
    
    # Store to dst[i .. i+3] at rcx + 8*i
    vmovupd [rcx + r10], ymm0
    
    # Increment i by 4
    add    rax, 4
    
    # Check if i < r8
    cmp    rax, r8
    jl     .Lvec_loop
.Lvec_done:
    
    # Scalar part: i from rax (which is either 1 if no vector work, or r8 after vector) to r9-1, i.e., while i < r9
    # But wait: if vector part ran, rax = r8 (or more). The scalar part should start from max(1, rax).
    # Actually the vector part processed i = 1, 5, 9, ..., up to < r8. After the loop, rax >= r8.
    # The remaining interior indices are from rax to n-2 (inclusive), which is rax to r9-1.
    # But if rax < 1 initially... no, rax starts at 1. If r8 <= 1, no vector iterations, rax=1.
    # So scalar loop: while rax < r9: process i=rax, rax++.
    
    cmp    rax, r9
    jge    .Lscalar_done
    
.Lscalar_loop:
    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    # src[i-1] at rdx + 8*i - 8
    # src[i]   at rdx + 8*i
    # src[i+1] at rdx + 8*i + 8
    # dst[i]   at rcx + 8*i
    
    # Compute 8*i
    mov    r10, rax
    shl    r10, 3
    
    movsd  xmm0, [rdx + r10 - 8]
    movsd  xmm1, [rdx + r10]
    addsd  xmm0, xmm0, xmm1
    movsd  xmm1, [rdx + r10 + 8]
    addsd  xmm0, xmm0, xmm1
    divsd  xmm0, [rel .Lconst_3.0]  # divide by 3.0 (only low double)
    movsd  [rcx + r10], xmm0
    
    add    rax, 1
    cmp    rax, r9
    jl     .Lscalar_loop
.Lscalar_done:
    
    # Swap source and destination
    xchg   rdx, rcx
    
    # Decrement half-steps
    dec    rdi
    jmp    .Lhalf_step

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align 16
.Lconst_3.0:
    .doubles 3.0, 3.0, 3.0, 3.0
    .size    .Lconst_3.0, 32
