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

    leaq (%rdi,%rdi), %rdi          # 2*tsteps
    vbroadcastsd .Lcst(%rip), %ymm15

    # r13 = 8*n
    movq %rsi, %r13
    shlq $3, %r13
    # r15 = 8*n*n
    movq %rsi, %r15
    imulq %rsi, %r15
    shlq $3, %r15
    # vector end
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

    leaq (%rdx,%rax), %r12      # src line
    leaq (%rcx,%rax), %r14      # dst line

    movq %r12, %rbx
    subq %r15, %rbx             # i-1
    movq %r12, %rbp
    addq %r15, %rbp             # i+1
    movq %r12, %r13             # save for j-1
    subq %r13, %r13             # clear
    movq %r13, %rax             # temp
    movq %rsi, %r13
    shlq $3, %r13
    movq %r12, %rax
    subq %r13, %rax             # j-1
    # save j+1 pointer in r13 (reuse r13 temporarily)
    movq %r12, %r13
    addq %r13, %r13             # 2*line_ptr
    movq %r12, %r15
    addq %r13, %r15             # j+1 will be computed differently
    
    # Actually let me redo this cleanly
    # r13 = 8*n was saved earlier, but we need it for j-1/j+1
    # Save line pointer in r15, compute j offsets
    movq %r12, %r15             # save src line
    movq %rsi, %r13
    shlq $3, %r13               # 8*n
    movq %r15, %rbx
    subq %r15, %rbx             # clear
    movq %r15, %rbp
    subq %rbp, %rbp             # clear
    
    # j-1: line - 8*n
    movq %r15, %r12
    subq %r13, %r12
    # j+1: line + 8*n
    movq %r15, %rbp
    addq %r13, %rbp

    # vector loop
    movq $1, %r10               # k
    cmpq %r11, %r10
    jge .Lscalar
.Lvec:
    vmovupd (%r15,%r10,8), %ymm0   # c
    vmovupd -%r15(%rbx,%r10,8), %ymm1  # i-1  <- wrong, fix this
    # Actually let me use separate registers for all pointers
    # r15 = line, rbx = line - r15_size, rbp = line + r15_size, r12 = line - 8*n, r13 = line + 8*n
    # But r13 is 8*n, so let me use different registers
    # Let me restart with proper register allocation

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

    leaq (%rdi,%rdi), %rdi          # 2*tsteps
    vbroadcastsd .Lcst(%rip), %ymm15

    # r13 = 8*n
    movq %rsi, %r13
    shlq $3, %r13
    # r15 = 8*n*n
    movq %rsi, %r15
    imulq %rsi, %r15
    shlq $3, %r15
    # vector end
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

    leaq (%rdx,%rax), %r12      # src line
    leaq (%rcx,%rax), %r14      # dst line

    # Set up six pointers around the center
    movq %r12, %rbx
    subq %r15, %rbx             # i-1
    movq %r12, %rbp
    addq %r15, %rbp             # i+1
    movq %r12, %r15_tmp         # save line
    movq %r12, %r13_tmp         # save line
    # j-1
    movq %r12, %r15_tmp
    subq %r13, %r15_tmp
    # j+1
    movq %r12, %r13_tmp
    addq %r13, %r13_tmp
    
    # But we have limited registers... let me use r8-r11 which are available
    # r8=i, r9=j, r10=k, r11=vec_end
    # We need: i-1, i+1, j-1, j+1, plus src and dst
    # Use: rbx=i-1, rbp=i+1, r13=j-1, r15=j+1, r12=src, r14=dst

    # Recompute properly:
    movq %r12, %rbx
    subq %r15, %rbx             # i-1
    movq %r12, %rbp
    addq %r15, %rbp             # i+1
    movq %r12, %r13
    subq %r13, %r13             # clear
    movq %rsi, %rax
    shlq $3, %rax
    movq %r12, %r15_tmp
    movq %r12, %r13_tmp
    subq %rax, %r13_tmp
    addq %rax, %r15_tmp
    # Now r13_tmp = j-1, r15_tmp = j+1, but we need them in persistent registers
    # Use rbx=line-1planes, rbp=line+1planes, r15=j-1, r13=j+1?
    # Let me swap: use r13 for j+1 and r15 for j-1

    # Actually let me just use:
    # r12 = src, r14 = dst, rbx = src - n*n*8, rbp = src + n*n*8, r13 = src - 8*n, r15 = src + 8*n
    # We need to preserve r13, r15 across the j loop, but we recompute them each iteration anyway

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

    leaq (%rdi,%rdi), %rdi          # 2*tsteps
    vbroadcastsd .Lcst(%rip), %ymm15

    # r13 = 8*n
    movq %rsi, %r13
    shlq $3, %r13
    # r15 = 8*n*n
    movq %rsi, %r15
    imulq %rsi, %r15
    shlq $3, %r15
    # vector end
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

    leaq (%rdx,%rax), %r12      # src line
    leaq (%rcx,%rax), %r14      # dst line

    # Set up pointers
    movq %r12, %rbx
    subq %r15, %rbx             # i-1
    movq %r12, %rbp
    addq %r15, %rbp             # i+1
    movq %r12, %r13
    subq %r13, %r13             # j-1 (temporary)
    # Actually we need a different approach
    # Use rsi*8 computed into a temp, then use r13 and r15 as j-1 and j+1
    movq %r12, %r13
    movq %r12, %r15
    subq %rsi_dec, %r13
    addq %rsi_dec, %r15
    # Oh wait, we need rsi*8, but rsi is n. Let me use rax for this.
    # Actually r13 and r15 are being used for plane stride and j offsets.
    # Let me use r8-r11 for loop control and use callee-saved for pointers.
    # 
    # Final clean version:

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

    leaq (%rdi,%rdi), %rdi          # 2*tsteps
    vbroadcastsd .Lcst(%rip), %ymm15

    # r13 = 8*n
    movq %rsi, %r13
    shlq $3, %r13
    # r15 = 8*n*n
    movq %rsi, %r15
    imulq %rsi, %r15
    shlq $3, %r15
    # vector end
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

    leaq (%rdx,%rax), %r12      # src line
    leaq (%rcx,%rax), %r14      # dst line

    # Set up: rbx=i-1, rbp=i+1, r13=j-1, r15=j+1
    movq %r12, %rbx
    subq %r15, %rbx             # i-1
    movq %r12, %rbp
    addq %r15, %rbp             # i+1
    movq %r12, %r13
    subq %r13, %r13             # clear
    movq %r12, %r15_tmp
    # Actually we can't use r13 and r15 because they hold the strides.
    # Let me use r8-r11 for the pointer variables instead.
    # r8=i, r9=j offset, r10=k (but we also need k for loop)
    # Use rbx=i-1, rbp=i+1, r12=j-1, r14=j+1, and keep r11 as vec end
    # But r14 is dst. Let me use:
    # rbx = i-1
    # rbp = i+1
    # r12 = src
    # r14 = dst
    # Use r9 for j-1 (reuse j offset)
    # Use r10 for j+1 (reuse k after moving it)
    # This is getting complicated. Let me just compute the offsets with rax each time.

    # Clean approach:
    movq %r12, %rbx
    subq %r15, %rbx             # i-1
    movq %r12, %rbp
    addq %r15, %rbp             # i+1
    
    # j-1 and j+1: use r13 and r15 after saving them
    pushq %r13
    pushq %r15
    movq %rsi, %rax
    shlq $3, %rax
    movq %r12, %r13
    subq %rax, %r13             # j-1
    movq %r12, %r15
    addq %rax, %r15             # j+1
    
    # Now r13 = j-1, r15 = j+1, but we need to restore r13 and r15 after the j loop
    # However this is inside the j loop, so we can just compute them each time.
    # Let me just use r8=line, r9=j-1, r10=j+1 (renaming loop variables)
    # Actually this works since we recompute all pointers each j iteration.

    # Let me use a simpler scheme:
    # Store the six pointers in: rbx, rbp, r13, r15, r12, r14
    # rbx = i-1, rbp = i+1, r13 = j-1, r15 = j+1, r12 = src, r14 = dst
    # We already have r12=src, r14=dst
    # Compute i-1 and i+1
    movq %r12, %rbx
    subq %r15, %rbx
    movq %r12, %rbp
    addq %r15, %rbp
    
    # Compute j-1 and j+1 (r13 and r15 are free now since we don't need strides in the inner loop)
    movq %r12, %r13
    subq %rsi_bytes, %r13       # need rsi_bytes = 8*n
    # We have r13 = 8*n saved at the top, but we clobbered it. Let me recompute:
    movq %rsi, %rax
    shlq $3, %rax
    movq %r12, %r13
    subq %rax, %r13             # j-1
    movq %r12, %r15
    addq %rax, %r15             # j+1

    # Wait, we lost r15 (plane stride) but we don't need it in the inner loop.
    # We needed it to compute i-1, i+1 which we've done.
    # Also we lost the plane stride for future iterations, but we recompute at each .Lj.
    # Problem: r15 was used as plane stride, now it's j+1. That's fine as long as we recompute plane stride before each .Lj.
    # But at .Lj we already have r15 as plane stride. We compute rbx, rbp from it, then overwrite r15.
    # After the inner loop we need r15 back as plane stride. So we should use a different register for plane stride.

    # OK let me just rewrite the whole thing cleanly with proper register allocation:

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

    leaq (%rdi,%rdi), %rdi          # 2*tsteps
    vbroadcastsd .Lcst(%rip), %ymm15

    # r15 = 8*n*n (plane stride in bytes)
    movq %rsi, %r15
    imulq %rsi, %r15
    shlq $3, %r15
    # r13 = 8*n (row stride in bytes)
    movq %rsi, %r13
    shlq $3, %r13
    # vector end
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

    leaq (%rdx,%rax), %r12      # src line
    leaq (%rcx,%rax), %r14      # dst line

    # Set up all pointers
    movq %r12, %rbx
    subq %r15, %rbx             # i-1
    movq %r12, %rbp
    addq %r15, %rbp             # i+1
    movq %r12, %r13
    subq %r13_bytes, %r13       # j-1 (need to save r13 first)
    movq %r12, %r15
    addq %r13_bytes, %r15       # j+1

    # But r13 = row stride, we need to preserve it
    # Let me use r9 for j offset, r10 for k, and we have:
    # rbx=i-1, rbp=i+1, r12=src, r14=dst, r13=j-1, r15=j+1
    # We need to preserve r13 (row stride) across the j loop, but we recompute it each iteration.
    # Actually we can just recompute r13 = 8*n at the start of each .Lj

    # The issue is that r15 is used as plane stride for computing i-1 and i+1, and then overwritten as j+1.
    # We need to either keep plane stride in a different register or recompute before using it again.
    # Solution: save plane stride in a stack slot or use another register.

    # Let me use r9 for j offset, and keep plane stride in r15.
    # For j-1 and j+1, use r13 and a spare register.

    # This is getting too complicated. Let me just write the code properly with clear register usage.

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

    leaq (%rdi,%rdi), %rdi          # 2*tsteps
    vbroadcastsd .Lcst(%rip), %ymm15

    # r15 = 8*n*n (plane stride)
    movq %rsi, %r15
    imulq %rsi, %r15
    shlq $3, %r15
    # r13 = 8*n (row stride)
    movq %rsi, %r13
    shlq $3, %r13
    # vector end
    movq %rsi, %rax
    subq $2, %rax
    andq $-4, %rax
    addq $1, %rax
    movq %rax, %r11

    # We'll keep:
    # r15 = plane stride (constant)
    # r13 = row stride (constant)
    # r12 = src line
    # r14 = dst line
    # rbx = i-1
    # rbp = i+1
    # For j-1 and j+1 we'll use r8 and r9 (reusing them after we're done with i,j loop control)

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

    leaq (%rdx,%rax), %r12      # src line
    leaq (%rcx,%rax), %r14      # dst line

    # Set up pointers
    movq %r12, %rbx
    subq %r15, %rbx             # i-1
    movq %r12, %rbp
    addq %r15, %rbp             # i+1
    # j-1 and j+1: use r8 and r9 (we're done with the outer loop vars for now)
    movq %r12, %r8
    subq %r13, %r8              # j-1
    movq %r12, %r9
    addq %r13, %r9              # j+1

    # Now we have:
    # r12 = src, r14 = dst, rbx = i-1, rbp = i+1, r8 = j-1, r9 = j+1
    # r10 = k, r11 = vec end

    # vector loop
    movq $1, %r10               # k
    cmpq %r11, %r10
    jge .Lscalar
.Lvec:
    vmovupd (%r12,%r10,8), %ymm0   # c
    vmovupd (%rbx,%r10,8), %ymm1   # i-1
    vmovupd (%rbp,%r10,8), %ymm2   # i+1
    vmovupd (%r8,%r10,8), %ymm3    # j-1
    vmovupd (%r9,%r10,8), %ymm4    # j+1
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

.Lscalar:
    cmpq %rsi, %r10
    jge .Lnext_j
.Lscalar_loop:
    movsd (%r12,%r10,8), %xmm0
    movsd (%rbx,%r10,8), %xmm1
    movsd (%rbp,%r10,8), %xmm2
    movsd (%r8,%r10,8), %xmm3
    movsd (%r9,%r10,8), %xmm4
    movsd -8(%r12,%r10,8), %xmm5
    movsd 8(%r12,%r10,8), %xmm6

    # compute same formula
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
    cmpq %rsi, %r10
    jl .Lscalar_loop

.Lnext_j:
    incq %r10
    jmp .Lj
.Lnext_i:
    incq %r8
    jmp .Li

.Ldone_half:
    # swap rdx and rcx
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
