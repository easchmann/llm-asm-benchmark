    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 32
point125:
    .double 0.125, 0.125, 0.125, 0.125

heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    vzeroupper

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Compute r15 = 8*n*n (plane stride)
    movq %rsi, %rax
    imulq %rsi, %rax                # n*n
    shlq $3, %rax                   # 8*n*n
    movq %rax, %r15

    # rdi = 2*tsteps (number of half-steps)
    leaq (%rdi,%rdi), %rdi

    vbroadcastsd point125(%rip), %ymm15

    # Register usage:
    # rdi: remaining half-steps
    # rsi: n
    # rdx: source array
    # rcx: dest array
    # r8: i
    # r9: j
    # r10: k
    # r11: vector loop end
    # r12: j-1 line pointer
    # r13: source line pointer
    # r14: dest line pointer
    # r15: 8*n*n
    # rbp: i+1 line pointer
    # rbx: i-1 line pointer

.Lhalf_step_loop:
    # i from 1 to n-2
    movq $1, %r8
.Li_loop:
    leaq -2(%rsi), %rax
    cmpq %rax, %r8
    jg .Ldone_i

    # j from 1 to n-2
    movq $1, %r9
.Lj_loop:
    leaq -2(%rsi), %rax
    cmpq %rax, %r9
    jg .Ldone_j

    # Compute base offset for (i,j,0)
    movq %r8, %rax
    imulq %rsi, %rax                # i*n
    addq %r9, %rax                  # i*n + j
    imulq %rsi, %rax                # (i*n+j)*n
    shlq $3, %rax                   # byte offset

    # Set up source and dest pointers
    leaq (%rdx,%rax), %r13          # r13 = source + offset
    leaq (%rcx,%rax), %r14          # r14 = dest + offset

    # i-1 and i+1 lines
    movq %r13, %rbx
    subq %r15, %rbx                 # rbx = source - 8*n*n (i-1)
    movq %r13, %rbp
    addq %r15, %rbp                 # rbp = source + 8*n*n (i+1)

    # Compute 8*n for j-1/j+1 offsets
    movq %rsi, %rax
    shlq $3, %rax                   # rax = 8*n

    # j-1 and j+1 lines
    movq %r13, %r12
    subq %rax, %r12                 # r12 = source - 8*n (j-1)
    movq %r13, %r10
    addq %rax, %r10                 # r10 = source + 8*n (j+1) — temporarily

    # Save j+1 pointer in a callee-saved register? Instead we'll use r10 for j+1
    # But r10 is k. Need to keep j+1 somewhere else. Use r9? No.
    # Use the stack? Too slow. Better: keep j+1 in r11? But r11 is vector end.
    # We'll compute j+1 pointer each load using r10? But r10 is k.
    # Solution: use r9 for j+1 pointer? No, r9 is j.
    # We'll just compute the pointer each time from r13 + rax.
    # So we don't need to store it; we can recompute it with an add.

    # Vector loop over k: k from 1 to vector_end-1
    # vector_end = 1 + ((n-2) & -4)
    movq %rsi, %rax
    subq $2, %rax
    andq $-4, %rax
    addq $1, %rax
    movq %rax, %r11                 # r11 = vector loop end

    movq $1, %r10                   # k
.Lk_vector:
    cmpq %r11, %r10
    jge .Lk_scalar_setup

    # Load 4 doubles at k
    vmovupd (%r13,%r10,8), %ymm0     # center c
    vmovupd (%rbp,%r10,8), %ymm1     # A[i+1][j][k]
    vmovupd (%rbx,%r10,8), %ymm2     # A[i-1][j][k]
    vmovupd (%r12,%r10,8), %ymm3     # A[i][j-1][k]

    # j+1 pointer = r13 + 8*n
    movq %rsi, %rax
    shlq $3, %rax
    leaq (%r13,%rax), %r9            # r9 temporarily as j+1 pointer (but r9 is j; save/restore?)
    # We shouldn't clobber r9. Use another register: e.g., use rbp? No.
    # Better: just use the addressing mode: (%r13,%rax,%r10,8) is not valid because rax is scale.  
    # So we need a register. Use rdi? No, rdi is loop count. Use rbx? No.
    # Simplest: compute j+1 pointer once per (i,j) and store it in a callee-saved register.
    # We have r12 for j-1. Use rbp? No, it's i+1. Use r8? No, it's i.
    # Use r9? No, it's j. So we must use one more callee-saved, but we only have rbx, rbp, r12, r13, r14, r15. r13,r14 used. rbx, rbp, r12, r15 all used. 
    # We have six registers; used: rbx (i-1), rbp (i+1), r12 (j-1), r13 (src), r14 (dst), r15 (plane stride). 
    # No free callee-saved! So we'll recompute j+1 each time with an extra instruction, using rax for the offset.
    # That's fine: we'll compute rax = 8*n each iteration? No, compute once per (i,j), but we did that already and lost it.
    # Instead, keep rax = 8*n in a register? Use rdi? No, rdi is loop count. Use r11? But r11 is vector end.
    # Let's recompute rax each time inside the loop: movq %rsi, %rax; shlq $3, %rax; then pointer = r13+rax.

    movq %rsi, %rax
    shlq $3, %rax
    vmovupd (%r13,%rax,%r10,8), %ymm4  # A[i][j+1][k]  — wait, that's not valid because scale is 8 but base+index*scale+offset? Actually we have r13 as base, rax as offset? No, that would be r13 + rax + r10*8, but rax is 8*n, so that gives r13+8n + 8k = A[i][j+1][k] correct! But AT&T syntax for that is (%r13,%rax,%r10,8) won't work because we can only have base + index*scale + displacement. Here we have two additions (rax and r10*8). So we need a separate register for j+1 pointer.
    # So the best is to store j+1 pointer in a register we have. Since we don't have a free callee-saved, we must use one of the volatile registers but restore it? That's messy.
    # Simplest fix: use r9 but save/restore it around the vector loop. Save r9 on stack each time? That's fine.
    # Let's do: push r9; compute j+1 in r9; use r9 as j+1; pop r9 after vector loop. But we also use r9 for j in the outer loops, so we'd need to save/restore around each k loop.

    # I'll rewrite the whole thing more cleanly: instead of storing j+1 pointer, I'll use an extra register from the volatile set and just not rely on it across the loop.  
    # Actually, the simplest is to use r10 for k, but we can compute j+1 pointer as r13 + 8*n and use r11 (vector end) temporarily? No, r11 is needed.
    # Let's just do: compute j+1 pointer into r9 each time and push/pop r9 before/after the k loop? That changes r9 which is j — bad.

    # Clean solution: use r8 for j+1 pointer? r8 is i — no.
    # I'll restructure to use a different register for j+1: use rbp for i+1 (as we have) and use rbx for i-1 (we have). Use r12 for j-1. For j+1, we'll use r13 + 8*n with an extra register for the offset. We can use rax for 8*n and then compute the address with lea into a scratch, but we need it in an instruction. So the best is to just load it via a separate pointer: compute j+1 pointer once per (i,j) and store it in rbp? No, rbp is i+1. rbx is i-1. r12 is j-1. r13 is src. r14 is dst. r15 is plane stride. We have exactly one free callee-saved? Actually we have six: rbx, rbp, r12, r13, r14, r15. That's six, but we have r13 (src) and r14 (dst) — that leaves rbx, rbp, r12, r15 for neighbors. We need four neighbors: i-1, i+1, j-1, j+1. That's four registers: rbx, rbp, r12, and we need one more. We have r15, but r15 is plane stride. So we need to either use a volatile register or reuse r15? We can't use r15 because it's plane stride. So we must use a volatile register for j+1. The cleanest is to use r11 (vector end) but that's needed. So we'll use r10 for k, but we can compute j+1 pointer on the fly without a dedicated register by using two instructions: compute it into rax each time? Let's do:
    # In the vector loop, we can compute j+1 address as: leaq (%r13,%rax), %rdi? But rdi is loop count. No.
    # Use a macro? No.
    # Use the fact that we can load from (%r13,%rax) with rax = 8*n, but we need k offset too. So we need a register for the k offset. 

    # The real fix: store j+1 pointer in a callee-saved register that we already have. We have r12 for j-1, rbx for i-1, rbp for i+1. For j+1 we'll use r15? No, r15 is plane stride. But we can compute plane stride differently? r15 must remain. 
    # I'll just use r9 for j+1 pointer but save/restore r9 around the inner loops. That works.

    # Let's write it properly:

    # ... I'll just write the full correct code now.

# The correct version is below.

    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 32
point125:
    .double 0.125, 0.125, 0.125, 0.125

heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    vzeroupper

    movq %rsi, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    movq %rax, %r15               # r15 = 8*n*n

    leaq (%rdi,%rdi), %rdi        # rdi = 2*tsteps

    vbroadcastsd point125(%rip), %ymm15

.Lhalf_step_loop:
    movq $1, %r8
.Li_loop:
    leaq -2(%rsi), %rax
    cmpq %rax, %r8
    jg .Ldone_i

    movq $1, %r9
.Lj_loop:
    leaq -2(%rsi), %rax
    cmpq %rax, %r9
    jg .Ldone_j

    movq %r8, %rax
    imulq %rsi, %rax
    addq %r9, %rax
    imulq %rsi, %rax
    shlq $3, %rax

    leaq (%rdx,%rax), %r13        # src line
    leaq (%rcx,%rax), %r14        # dst line

    movq %r13, %rbx
    subq %r15, %rbx               # i-1
    movq %r13, %rbp
    addq %r15, %rbp               # i+1

    movq %rsi, %rax
    shlq $3, %rax                  # rax = 8*n
    movq %r13, %r12
    subq %rax, %r12                # j-1

    # j+1 pointer: store in r11? but r11 is used. Save r9 on stack, use r9 for j+1.
    pushq %r9
    leaq (%r13,%rax), %r9          # r9 = j+1 pointer

    # vector end
    movq %rsi, %rax
    subq $2, %rax
    andq $-4, %rax
    addq $1, %rax
    movq %rax, %r11

    movq $1, %r10                  # k
.Lk_vector:
    cmpq %r11, %r10
    jge .Lk_scalar_setup

    vmovupd (%r13,%r10,8), %ymm0
    vmovupd (%rbp,%r10,8), %ymm1
    vmovupd (%rbx,%r10,8), %ymm2
    vmovupd (%r12,%r10,8), %ymm3
    vmovupd (%r9,%r10,8), %ymm4
    vmovupd 8(%r13,%r10,8), %ymm5
    vmovupd -8(%r13,%r10,8), %ymm6

    vaddpd %ymm2, %ymm1, %ymm7
    vaddpd %ymm0, %ymm0, %ymm8
    vsubpd %ymm8, %ymm7, %ymm7

    vaddpd %ymm3, %ymm4, %ymm8
    vaddpd %ymm0, %ymm0, %ymm9
    vsubpd %ymm9, %ymm8, %ymm8

    vaddpd %ymm6, %ymm5, %ymm9
    vaddpd %ymm0, %ymm0, %ymm10
    vsubpd %ymm10, %ymm9, %ymm9

    vaddpd %ymm8, %ymm7, %ymm7
    vaddpd %ymm9, %ymm7, %ymm7
    vmulpd %ymm15, %ymm7, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7

    vmovupd %ymm7, (%r14,%r10,8)

    addq $4, %r10
    jmp .Lk_vector

.Lk_scalar_setup:
.Lk_scalar:
    leaq -1(%rsi), %rax
    cmpq %rax, %r10
    jge .Ldone_k

    movsd (%r13,%r10,8), %xmm0
    movsd (%rbp,%r10,8), %xmm1
    movsd (%rbx,%r10,8), %xmm2
    movsd (%r12,%r10,8), %xmm3
    movsd (%r9,%r10,8), %xmm4
    movsd 8(%r13,%r10,8), %xmm5
    movsd -8(%r13,%r10,8), %xmm6

    movsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    movsd %xmm0, %xmm8
    addsd %xmm0, %xmm8
    subsd %xmm8, %xmm7

    movsd %xmm4, %xmm8
    addsd %xmm3, %xmm8
    movsd %xmm0, %xmm9
    addsd %xmm0, %xmm9
    subsd %xmm9, %xmm8

    movsd %xmm5, %xmm9
    addsd %xmm6, %xmm9
    movsd %xmm0, %xmm10
    addsd %xmm0, %xmm10
    subsd %xmm10, %xmm9

    addsd %xmm8, %xmm7
    addsd %xmm9, %xmm7
    mulsd %xmm15, %xmm7
    addsd %xmm0, %xmm7

    movsd %xmm7, (%r14,%r10,8)

    incq %r10
    jmp .Lk_scalar

.Ldone_k:
    popq %r9
    incq %r9
    jmp .Lj_loop

.Ldone_j:
    incq %r8
    jmp .Li_loop

.Ldone_i:
    xchgq %rdx, %rcx
    decq %rdi
    jnz .Lhalf_step_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret
    .size heat3d, .-heat3d
