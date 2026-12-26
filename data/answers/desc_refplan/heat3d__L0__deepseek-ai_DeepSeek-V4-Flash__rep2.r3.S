    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    leaq (%rdi,%rdi), %rdi          # 2*tsteps half-steps
    vbroadcastsd .Lcst(%rip), %ymm15

    # r15 = 8*n*n (plane stride in bytes)
    movq %rsi, %r15
    imulq %rsi, %r15
    shlq $3, %r15
    # r13 = 8*n (row stride in bytes)
    movq %rsi, %r13
    shlq $3, %r13
    # vector end (1 + ((n-2) & -4))
    movq %rsi, %rax
    subq $2, %rax
    andq $-4, %rax
    addq $1, %rax
    movq %rax, %r11

.Lhalf:
    movq $1, %r8
.Li:
    cmpq %rsi, %r8
    jge .Ldone_half
    movq %r8, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    movq %rax, %r9

    movq $1, %r10
.Lj:
    cmpq %rsi, %r10
    jge .Lnext_i
    leaq (%r9,%r10), %rax
    imulq %rsi, %rax
    shlq $3, %rax

    leaq (%rdx,%rax), %r12      # src line (current i,j)
    leaq (%rcx,%rax), %r14      # dst line

    # Set up six pointers:
    movq %r12, %rbx
    subq %r15, %rbx             # i-1
    movq %r12, %rbp
    addq %r15, %rbp             # i+1
    movq %r12, %rax
    subq %r13, %rax             # j-1
    movq %r12, %rcx
    addq %r13, %rcx             # j+1
    
    # Save j-1 and j+1 pointers in r13 and r15 (they are free now)
    # Actually need to preserve r13 and r15; use r13 for j-1 and r15 for j+1
    # But r13 and r15 are used for strides. So we'll use push/pop or reuse
    # Better: use rdi and rsi as temporaries since they are not needed here
    # rdi = tsteps, rsi = n, but they are preserved across loops
    # We'll use rdi and rsi as temporaries and restore them
    
    # Save rdi (tsteps) and rsi (n) if we need them later
    # Actually rdi is the loop counter for half-steps and rsi is n
    # We need rsi for loop bounds, so use rdi and rsi carefully
    # Use rdi for j-1 and rsi for j+1, but save rdi first
    # Since rdi is the half-step counter, we can't clobber it
    # Better: use rcx and rdx? No, rdx is source.
    # Use rbx and rbp? They are used for i-1 and i+1.
    # Use r13 and r15? They are used for strides, but we can restore them later
    # Simplest: use r8 and r9 as temporaries for j-1/j+1 since they are free
    
    movq %rax, %r13             # j-1  -- but r13 is stride; need to preserve it
    movq %rcx, %r15             # j+1  -- but r15 is stride; need to preserve it
    # Save original strides on stack? Or better use r8 and r9
    # Let's use r8 and r9 for j-1 and j+1, and restore r8 and r9 after
    # Actually r8 = i, r9 = offset, r10 = j, r11 = vector end
    # We can use rbx for j-1 and rbp for j+1 after we're done with i-1/i+1?
    # No, we need i-1 and i+1 for the loop.
    # Compromise: use r13 for j-1 and r15 for j+1, and save original r13/r15
    # Let's just use separate registers: use rdi and rsi for j-1/j+1
    # But rdi is the half-step counter and rsi=n.
    # Since we need rsi for loop bound, we can use rdi for j-1 and rsi for j+1
    # only if we save rdi first. Since rdi is only used in .Lhalf check,
    # we can save it on stack.
    
    # I'll use a cleaner approach: use r13 for j-1 and r15 for j+1,
    # but preserve original r13 and r15 by pushing them onto stack.
    # Actually we already pushed r13 and r15 at entry. We can push them again
    # temporarily to preserve their values, but that complicates.
    
    # Better: use r13 for j-1 and r15 for j+1, and restore r13/r15 after
    # the j-loop. Let's just do that.
    
    # We'll use r13 for j-1 and r15 for j+1
    # But we need original r13 (row stride) and r15 (plane stride) throughout.
    # So let's store them in other callee-saved registers that are not used.
    # We have rbx, rbp, r12, r13, r14, r15. r12 is used for src line pointer,
    # r14 for dst. Let's use rbp for j-1 and r15 for j+1? rbp is i+1 pointer.
    
    # I'll just use r8 and r9 as temporaries for j-1 and j+1, and save r8/r9
    # after we're done with them (since r8 is i, r9 is offset).
    # Actually r8 = i, r9 = offset are both needed for the outer loop.
    # We can use r11 and rdi? No, r11 = vector end.
    
    # Conclusion: Use r13 for j-1 and r15 for j+1, but store original r13/r15
    # on the stack at the beginning of the j-loop.

    # Save original r13 and r15
    pushq %r13
    pushq %r15
    
    movq %rax, %r13             # j-1 pointer
    movq %rcx, %r15             # j+1 pointer
    
    movq $1, %r10               # k
    
    # vector loop
    cmpq %r11, %r10
    jge .Lscalar_loop

.Lvec:
    vmovupd (%r12,%r10,8), %ymm0   # c
    vmovupd (%rbx,%r10,8), %ymm1   # i-1
    vmovupd (%rbp,%r10,8), %ymm2   # i+1
    vmovupd (%r13,%r10,8), %ymm3   # j-1
    vmovupd (%r15,%r10,8), %ymm4   # j+1
    vmovupd -8(%r12,%r10,8), %ymm5 # k-1
    vmovupd 8(%r12,%r10,8), %ymm6  # k+1

    # d_i = (i+1) - 2*c + (i-1)
    vsubpd %ymm2, %ymm0, %ymm7
    vsubpd %ymm0, %ymm7, %ymm7
    vaddpd %ymm1, %ymm7, %ymm7
    # d_j = (j+1) - 2*c + (j-1)
    vsubpd %ymm4, %ymm0, %ymm8
    vsubpd %ymm0, %ymm8, %ymm8
    vaddpd %ymm3, %ymm8, %ymm8
    # d_k = (k+1) - 2*c + (k-1)
    vsubpd %ymm6, %ymm0, %ymm9
    vsubpd %ymm0, %ymm9, %ymm9
    vaddpd %ymm5, %ymm9, %ymm9

    # result = ((0.125*d_i + 0.125*d_j) + 0.125*d_k) + c
    vmulpd %ymm15, %ymm7, %ymm7
    vmulpd %ymm15, %ymm8, %ymm8
    vmulpd %ymm15, %ymm9, %ymm9
    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm7, %ymm9, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7

    vmovupd %ymm7, (%r14,%r10,8)

    addq $4, %r10
    cmpq %r11, %r10
    jl .Lvec

.Lscalar_loop:
    cmpq %rsi, %r10
    jge .Lnext_j

    movsd (%r12,%r10,8), %xmm0
    movsd (%rbx,%r10,8), %xmm1
    movsd (%rbp,%r10,8), %xmm2
    movsd (%r13,%r10,8), %xmm3
    movsd (%r15,%r10,8), %xmm4
    movsd -8(%r12,%r10,8), %xmm5
    movsd 8(%r12,%r10,8), %xmm6

    # compute same formula using scalar ops
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm2, %xmm8
    subsd %xmm7, %xmm8
    addsd %xmm1, %xmm8
    mulsd %xmm15, %xmm8

    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm4, %xmm9
    subsd %xmm7, %xmm9
    addsd %xmm3, %xmm9
    mulsd %xmm15, %xmm9

    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm6, %xmm10
    subsd %xmm7, %xmm10
    addsd %xmm5, %xmm10
    mulsd %xmm15, %xmm10

    addsd %xmm8, %xmm9
    addsd %xmm9, %xmm10
    addsd %xmm0, %xmm10
    movsd %xmm10, (%r14,%r10,8)

    incq %r10
    jmp .Lscalar_loop

.Lnext_j:
    # restore r13 and r15
    popq %r15
    popq %r13
    
    incq %r10
    movq %r10, %rax
    cmpq %rsi, %r10
    jl .Lj
    jmp .Lnext_i

.Lnext_i:
    incq %r8
    jmp .Li

.Ldone_half:
    xchgq %rdx, %rcx
    decq %rdi
    jnz .Lhalf

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
    .align 32
.Lcst:
    .double 0.125
    .fill 3,8,0
