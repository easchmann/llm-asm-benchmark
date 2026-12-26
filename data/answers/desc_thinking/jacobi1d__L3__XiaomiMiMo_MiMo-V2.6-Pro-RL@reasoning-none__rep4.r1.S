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

    # Load constant 1/3 into xmm15
    movabs rax, 0x3FD5555555555555  # double 1.0 / 3.0
    movq   xmm15, rax

    # Broadcast 1/3.0 into ymm15
    vbroadcastsd ymm15, xmm15

    # Outer loop counter
    test   r11, r11
    jle    .Ldone
    
.Ltime:
    # Update B from A
    mov    rsi, r8            # rsi = A (base)
    mov    rdi, r9            # rdi = B (base)
    
    # count = n - 2 (number of interior elements)
    mov    rdx, r10
    sub    rdx, 2
    
    test   rdx, rdx
    jle    .LskipB
    
    lea    rcx, [rsi + 8]     # rcx = &A[1] (middle stream)
    add    rsi, 24            # rsi = &A[3] (right stream)
    add    rdi, 8             # rdi = &B[1] (output)
    
.LvecB:
    cmp    rdx, 4
    jl     .LscalarB
    
    # Load A[i-1..i+2], A[i..i+3], A[i+1..i+4]
    vmovupd ymm0, [rcx - 16]    # A[i-1 .. i+2]
    vmovupd ymm1, [rcx]         # A[i .. i+3]
    vmovupd ymm2, [rsi]         # A[i+1 .. i+4]
    
    vaddpd  ymm3, ymm0, ymm1
    vaddpd  ymm3, ymm3, ymm2
    vmulpd  ymm3, ymm3, ymm15
    
    vmovupd [rdi], ymm3
    
    add    rcx, 32
    add    rsi, 32
    add    rdi, 32
    sub    rdx, 4
    jmp    .LvecB

.LscalarB:
    test   rdx, rdx
    jle    .LskipB
    
.LscalarBLoop:
    vmovsd  xmm0, [rcx - 8]    # A[i-1]
    vmovsd  xmm1, [rcx]        # A[i]
    vmovsd  xmm2, [rsi]        # A[i+1]
    
    vaddsd  xmm3, xmm0, xmm1
    vaddsd  xmm3, xmm3, xmm2
    vmulsd  xmm3, xmm3, xmm15
    
    vmovsd  [rdi], xmm3
    
    add    rcx, 8
    add    rsi, 8
    add    rdi, 8
    dec    rdx
    jg     .LscalarBLoop

.LskipB:
    # Now update A from B
    mov    rsi, r9            # rsi = B (base)
    mov    rdi, r8            # rdi = A (base)
    
    # count = n - 2
    mov    rdx, r10
    sub    rdx, 2
    
    test   rdx, rdx
    jle    .LskipA
    
    lea    rcx, [rsi + 8]     # rcx = &B[1] (middle stream)
    add    rsi, 24            # rsi = &B[3] (right stream)
    add    rdi, 8             # rdi = &A[1] (output)
    
.LvecA:
    cmp    rdx, 4
    jl     .LscalarA
    
    vmovupd ymm0, [rcx - 16]    # B[i-1 .. i+2]
    vmovupd ymm1, [rcx]         # B[i .. i+3]
    vmovupd ymm2, [rsi]         # B[i+1 .. i+4]
    
    vaddpd  ymm3, ymm0, ymm1
    vaddpd  ymm3, ymm3, ymm2
    vmulpd  ymm3, ymm3, ymm15
    
    vmovupd [rdi], ymm3
    
    add    rcx, 32
    add    rsi, 32
    add    rdi, 32
    sub    rdx, 4
    jmp    .LvecA

.LscalarA:
    test   rdx, rdx
    jle    .LskipA
    
.LscalarALoop:
    vmovsd  xmm0, [rcx - 8]    # B[i-1]
    vmovsd  xmm1, [rcx]        # B[i]
    vmovsd  xmm2, [rsi]        # B[i+1]
    
    vaddsd  xmm3, xmm0, xmm1
    vaddsd  xmm3, xmm3, xmm2
    vmulsd  xmm3, xmm3, xmm15
    
    vmovsd  [rdi], xmm3
    
    add    rcx, 8
    add    rsi, 8
    add    rdi, 8
    dec    rdx
    jg     .LscalarALoop

.LskipA:
    # Decrement time steps and loop
    dec    r11
    jg     .Ltime
    
.Ldone:
    vzeroupper
    pop    rbp
    ret
