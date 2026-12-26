.intel_syntax noprefix
.text

.globl jacobi1d
# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi1d:
    push   rbp
    mov    rbp, rsp
    
    # Keep A and B in registers
    mov    r8, rdx            # r8 = A
    mov    r9, rcx            # r9 = B
    mov    r10, rsi           # r10 = n
    mov    r11, rdi           # r11 = tsteps

    # We will need to compute for index i from 1 to n-2
    # vectors of 2 doubles (XMM) or use scalar operations
    # Since the operation is a sliding window average: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    
    # For alignment and simplicity, we can use XMM registers.
    # Load constant 1/3 into xmm15
    movabs rax, 0x3FD5555555555555 # double 1.0 / 3.0
    movq   xmm15, rax

    # Outer loop counter
    test   r11, r11
    jle    .Ldone
    
.Ltime:
    # Update B from A
    # i = 1
    mov    rdi, r10           # rdi = n
    sub    rdi, 2             # rdi = n-2
    
    # Pointer to A[0], B[0]
    mov    rsi, r8            # rsi = A ptr
    mov    rcx, r9            # rcx = B ptr
    
    # Loop counter for B update
    mov    rdx, rdi           # rdx = n-2
    
    test   rdx, rdx
    jle    .LskipB
    
    xor    rax, rax           # i = 0 represents index i=1
    mov    rax, 1
    
.LloopB:
    # load A[i-1], A[i], A[i+1]
    # rsi is &A[0]
    dec    rax                # rax = i-1
    movsd  xmm0, [rsi + rax*8]    # A[i-1]
    inc    rax
    movsd  xmm1, [rsi + rax*8]    # A[i]
    inc    rax
    movsd  xmm2, [rsi + rax*8]    # A[i+1]
    dec    rax                # restore i
    
    addsd  xmm0, xmm1
    addsd  xmm0, xmm2
    mulsd  xmm0, xmm15
    
    # Store B[i]
    movsd  [rcx + rax*8], xmm0
    
    inc    rax
    cmp    rax, r10           # if i == n, done. Loop condition is i < n-1 
    jl     .LloopB
    
    # Actually loop condition: i goes from 1 to n-2. So if i == n-1, stop.
    # Let's adjust the loop condition. 
    # Wait, I used rax < r10 as the condition. The loop runs while rax < r10.
    # But we want rax to run from 1 to n-2.
    # The last iteration uses i = n-2. After inc rax, it becomes n-1.
    # rax < r10 means n-1 < n. True. Next iteration i=n-1. We don't want that.
    
    # Fixing the loop:
    # We want to iterate while i <= n-2.
    
.LskipB:
    # Wait, the loop logic had a bug. Let's rewrite cleanly.

    # We need to write a vectorized loop or scalar loop.
    
    # Let's write a vectorized loop using XMM or YMM.
    # The function allows AVX2.
    # 4 doubles in YMM.
    
    # First, let's handle the tail or just use scalar if simple.
    # But performance is expected. AVX2 is preferred.
    
    # Re-initialize pointers
    mov    rsi, r8
    mov    rcx, r9
    
    # loop count n-2
    mov    rdx, r10
    sub    rdx, 2
    # rdx = elements to compute
    
    # We need to compute B[1..n-2].
    
    # Broadcast 1/3.0 into ymm15
    vbroadcastsd ymm15, xmm15
    
    # Pointer to B[1]
    lea    rdi, [rcx + 8]
    
    # Vector loop
.LvecB:
    cmp    rdx, 4
    jl     .LscalarB
    
    # Load A[i-1], A[i], A[i+1] at current stream
    # We need to process B[1..n-2].
    
    # Vector approach:
    # We want to compute sum of 3 vectors shifted by 1.
    # A[i-1]: load [rsi] at index 0
    # A[i]  : load [rsi+8]
    # A[i+1]: load [rsi+16]
    
    # However, alignment might be tricky. We can use unaligned loads.
    
    vmovupd ymm0, [rsi]          # A[i-1 .. i+2]
    vmovupd ymm1, [rsi+8]        # A[i .. i+3]
    vmovupd ymm2, [rsi+16]       # A[i+1 .. i+4]
    
    vaddpd  ymm3, ymm0, ymm1
    vaddpd  ymm3, ymm3, ymm2
    vmulpd  ymm3, ymm3, ymm15
    
    vmovupd [rdi], ymm3
    
    add    rsi, 32              # advance by 4 doubles
    add    rdi, 32
    sub    rdx, 4
    jmp    .LvecB

.LscalarB:
    test   rdx, rdx
    jle    .LdoneB
    
    # scalar loop for remaining
    # rsi points to next 3-element window start (A[i-1])
    # rdi points to B[i]
    
.LscalarBLoop:
    vmovsd  xmm0, [rsi]         # A[i-1]
    vmovsd  xmm1, [rsi+8]       # A[i]
    vmovsd  xmm2, [rsi+16]      # A[i+1]
    
    vaddsd  xmm3, xmm0, xmm1
    vaddsd  xmm3, xmm3, xmm2
    vmulsd  xmm3, xmm3, xmm15
    
    vmovsd  [rdi], xmm3
    
    add    rsi, 8
    add    rdi, 8
    dec    rdx
    jg     .LscalarBLoop

.LdoneB:
    # Now update A from B
    # Same logic.
    
    mov    rsi, r9            # rsi = B
    mov    rcx, r8            # rcx = A
    mov    rdx, r10
    sub    rdx, 2             # count = n-2
    
    lea    rdi, [rcx + 8]     # rdi = &A[1]
    
.LvecA:
    cmp    rdx, 4
    jl     .LscalarA
    
    vmovupd ymm0, [rsi]
    vmovupd ymm1, [rsi+8]
    vmovupd ymm2, [rsi+16]
    
    vaddpd  ymm3, ymm0, ymm1
    vaddpd  ymm3, ymm3, ymm2
    vmulpd  ymm3, ymm3, ymm15
    
    vmovupd [rdi], ymm3
    
    add    rsi, 32
    add    rdi, 32
    sub    rdx, 4
    jmp    .LvecA

.LscalarA:
    test   rdx, rdx
    jle    .LdoneA
    
.LscalarALoop:
    vmovsd  xmm0, [rsi]
    vmovsd  xmm1, [rsi+8]
    vmovsd  xmm2, [rsi+16]
    
    vaddsd  xmm3, xmm0, xmm1
    vaddsd  xmm3, xmm3, xmm2
    vmulsd  xmm3, xmm3, xmm15
    
    vmovsd  [rdi], xmm3
    
    add    rsi, 8
    add    rdi, 8
    dec    rdx
    jg     .LscalarALoop

.LdoneA:
    # Decrement time steps and loop
    dec    r11
    jg     .Ltime
    
.Ldone:
    vzeroupper
    pop    rbp
    ret
