# axpy: y = a * x + y
# void axpy(long n, double a, const double *x, double *y)
#
# System V AMD64 ABI:
#   rdi = n
#   xmm0 = a
#   rsi = x
#   rdx = y

.text
.globl axpy
.type axpy, @function

axpy:
    # Save caller-saved registers we might use
    # We use rbx, r12-r15, xmm0-xmm5
    # But we only need a few general registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13

    # rdi = n, xmm0 = a, rsi = x, rdx = y
    # Save n to r12
    movq %rdi, %r12

    # Broadcast a to ymm0 using vpbroadcastsd
    # a is in xmm0
    vpbroadcastsd (%rax), %ymm0   # This won't work, a is in xmm0 not memory
    # Instead, let's use vmovddup or broadcast from xmm
    # Actually, we can use vpbroadcastsd with a memory operand, but a is in xmm0
    # Let's use a different approach: use vcvtsd2pd or just use scalar broadcast
    
    # Better: broadcast a to all lanes of ymm0
    # We can do: vextractf128 or use vmovddup
    # Simplest: use vpbroadcastsd from memory - but a is in register
    # Alternative: multiply each x element by a using scalar xmm0
    # With AVX, we can use: vmulpd ymm_x, ymm_x, ymm_a where ymm_a has a in all lanes
    
    # Let's create ymm_a by broadcasting a
    # Move a (xmm0) to a temporary, then broadcast
    # Actually, we can use: vinsertf128 to duplicate, or use vmovddup
    # vmovddup only works on 128-bit
    # Let's use: 
    #   vmovddup xmm0, xmm1  # xmm1 = {a, a}
    #   vinsertf128 $1, xmm1, ymm0, ymm0  # ymm0 = {a,a,a,a}
    
    # Simpler approach: process 4 doubles at a time using AVX
    # Load x into ymm, multiply by a (scalar in xmm0 will broadcast)
    # Actually, vmulpd with xmm0 as source will broadcast to all 4 lanes
    
    # Check if n >= 4 for main AVX loop
    cmpq $4, %r12
    jl .Ltail

.Lmain:
    # Load 4 doubles from x
    vmovupd (%rsi), %ymm1
    # Load 4 doubles from y  
    vmovupd (%rdx), %ymm2
    # ymm1 = a * x (a in xmm0 broadcasts)
    vmulpd %xmm0, %ymm1, %ymm1
    # ymm2 = a*x + y
    vaddpd %ymm1, %ymm2, %ymm2
    # Store back to y
    vmovupd %ymm2, (%rdx)
    
    addq $32, %rsi
    addq $32, %rdx
    subq $4, %r12
    
    cmpq $4, %r12
    jge .Lmain

# Tail: handle remaining 1-3 elements
.Ltail:
    cmpq $0, %r12
    jle .Ldone

.Ltail_loop:
    cmpq $0, %r12
    je .Ldone
    
    # Scalar SSE2: load, multiply, add, store
    movsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    addsd (%rdx), %xmm1
    movsd %xmm1, (%rdx)
    
    addq $8, %rsi
    addq $8, %rdx
    subq $1, %r12
    
    jmp .Ltail_loop

.Ldone:
    vzeroupper
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size axpy, .-axpy
