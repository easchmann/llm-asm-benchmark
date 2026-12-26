    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Move parameters to callee-saved storage
    movq %rdi, %rbp   # n
    movq %rsi, %r12   # A
    movq %rdx, %r13   # B
    movq %rcx, %r14   # tmp
    movq %r8,  %r15   # x
    movq %r9,  %rbx   # y
    
    # Save alpha and beta in callee-free XMM registers
    vmovapd %xmm0, %xmm6  # alpha (only low 64 bits used)
    vmovapd %xmm1, %xmm7  # beta  (only low 64 bits used)
    
    xorq %rdi, %rdi       # i = 0 (row counter)

.Lrow_loop:
    cmpq %rbp, %rdi
    jge .Ldone
    
    # accA = ymm0 = 0, accB = ymm1 = 0
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    
    # Compute rsi = (n/4)*4 (elements done via vectors)
    movq %rbp, %rsi
    shrq $2, %rsi
    shlq $2, %rsi        # rsi = (n/4)*4 (elements)
    
    # Vectorized loop: process rsi elements
    testq %rsi, %rsi
    jz .Lscalar_loop
    
    xorq %r8, %r8        # byte offset (0)
    movq %rsi, %rcx      # loop count in bytes -> increment
    # Actually let's process rsi/4 vectors, each 32 bytes.
    # Use rcx as vector count = rsi/4
    shrq $2, %rcx        # rcx = rsi/4 = n/4 (vector count)

.Lvec_loop:
    vmovupd (%r12,%r8), %ymm2    # A row
    vmovupd (%r15,%r8), %ymm3    # x
    vfmadd231pd %ymm3, %ymm2, %ymm0   # accA += A*x
    
    vmovupd (%r13,%r8), %ymm4    # B row
    vfmadd231pd %ymm3, %ymm4, %ymm1   # accB += B*x
    
    addq $32, %r8
    decq %rcx
    jnz .Lvec_loop

.Lscalar_loop:
    # Process remaining elements (from rsi to n)
    cmpq %rbp, %rsi
    jge .Lhsum
    
    movq %rsi, %r8
    shlq $3, %r8         # byte offset
    
    vmovsd (%r12,%r8), %xmm2
    vmovsd (%r15,%r8), %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm0
    
    vmovsd (%r13,%r8), %xmm2
    vfmadd231sd %xmm3, %xmm2, %xmm1
    
    incq %rsi
    jmp .Lscalar_loop

.Lhsum:
    # Horizontal sum of ymm0 -> xmm0 (dot product result A)
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0    # xmm0 = dotA
    
    # Same for ymm1 -> xmm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vpermilpd $1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1    # xmm1 = dotB
    
    # tmp[i] = alpha * dotA
    # y[i] = alpha*dotA + beta*dotB
    vmulsd %xmm6, %xmm0, %xmm2   # xmm2 = alpha * dotA
    vmovsd %xmm2, (%r14)         # tmp[i]
    
    vmulsd %xmm7, %xmm1, %xmm3   # xmm3 = beta * dotB
    vaddsd %xmm3, %xmm2, %xmm3   # alpha*dotA + beta*dotB
    vmovsd %xmm3, (%rbx)         # y[i]
    
    # Advance row pointers
    movq %rbp, %rax
    shlq $3, %rax        # rax = n*8 (bytes per row)
    addq %rax, %r12      # A += n*8
    addq %rax, %r13      # B += n*8
    addq $8, %r14        # tmp++
    addq $8, %rbx        # y++
    
    incq %rdi
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    # Restore callee-saved
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .note.GNU-stack,"",@progbits
