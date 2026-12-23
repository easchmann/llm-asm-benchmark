    .text
    .globl trmm
trmm:
    # rdi: m
    # rsi: n
    # xmm0: alpha
    # rcx: A
    # r8: B
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rcx, %r12      # r12: A base
    movq %rdi, %r13      # r13: m
    movq %rsi, %r14      # r14: n
    
    # r10 = m * 8 (A column stride)
    leaq (,%r13,8), %r10
    
    # r11 = n * 8 (B row stride)
    leaq (,%r14,8), %r11
    
    # rbx = i (0)
    xorl %ebx, %ebx
    
.Lloop_i:
    cmpq %r13, %rbx
    jge .Ldone
    
    # rsi = &B[i][0] = B + i * n * 8
    leaq (%r8, %rbx, 8), %rax       # rax = B + i*8
    # Wait, i * n * 8 = i * r11
    movq %rbx, %rax
    imulq %r11, %rax                # rax = i * n * 8
    leaq (%r8, %rax), %rsi          # rsi = &B[i][0]
    
    # rdi = &A[i][i] (though strictly we only use A[k][i] for k > i)
    # A[k][i] is located at r12 + (k*m + i)*8 = r12 + k*(m*8) + i*8
    # We want to start at k = i+1. rdx will be the ptr to A elements.
    # &A[i+1][i] = r12 + (i+1)*m*8 + i*8
    # Let's initialize rdx per j-block or just outside?
    # Actually we can just compute it every time.
    
    # j loop setup
    xorl %r15d, %r15d    # r15 = j
    # rcx = ptr to &B[i][j] row i
    movq %rsi, %rcx
    
.Lloop_j_vec:
    # Check if j + 4 <= n
    movq %r14, %rax
    subq %r15, %rax
    cmpq $4, %rax
    jl .Lloop_j_scalar
    
    # Vector body
    # rsi: ptr to B[i][j..j+3] (currently rcx)
    # We'll use rbp for the running pointer of B[i] row inside the j loops, and rcx for k-loop subtraction.
    
    # But we need register space. Let's reserve rbp for 'base of current j-block for B row i'.
    movq %rcx, %rbp
    
    # Load B[i][j..j+3]
    vmovupd (%rbp), %ymm1
    
    # Setup k ptrs
    # rdx = &A[i+1][i]
    # rax = &B[i+1][j]
    
    # &A[i+1][i] = r12 + (i+1)*r10 + i*8
    movq %rbx, %rdx
    incq %rdx               # i+1
    imulq %r10, %rdx        # (i+1)*m*8
    leaq (%rdx, %rbx, 8), %rdx
    addq %r12, %rdx         # rdx = &A[i+1][i]
    
    # &B[i+1][j] = r8 + (i+1)*r11 + j*8
    movq %rbx, %rax
    incq %rax               # i+1
    imulq %r11, %rax        # (i+1)*n*8
    leaq (%rax, %r15, 8), %rax
    addq %r8, %rax          # rax = &B[i+1][j]
    
    # k counter = m - (i+1)
    movq %r13, %rcx
    subq %rbx, %rcx
    decq %rcx
    
    testq %rcx, %rcx
    jle .Lk_vec_done
    
.Lk_loop_vec:
    vbroadcastsd (%rdx), %ymm2
    vmovupd (%rax), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    
    addq %r10, %rdx
    addq %r11, %rax
    
    decq %rcx
    jnz .Lk_loop_vec
    
.Lk_vec_done:
    # Multiply by alpha
    vbroadcastsd %xmm0, %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    
    # Store
    vmovupd %ymm1, (%rbp)
    
    # Advance j
    addq $4, %r15
    addq $32, %rcx               # rcx was 0, set it to ptr?
    # Wait, rcx is now 0. Let's use rbp to advance? No, rbp was B[i][j].
    # Let's fix the pointer update.
    # We need rcx = B[i][0] + j*8.
    # Let's just recompute in `Lloop_j_vec` on every iteration, but that's expensive.
    # Simplest fix: change rcx semantics. Let's keep rcx as the running B[i][j] pointer.
    # But I clobbered rcx as the counter in the k-loop.
    # Let's move the counter to a register we can spare.
    # We have rax, rdx, rbp.
    # Let's use `rbp` as the B[i][j] pointer.
    
    # Too late, structure is built. Let's just use `rcx` as the B[i][j] pointer in `Lloop_j_vec`.
    # So we need to increment rcx by 32 here.
    # BUT wait, `rcx` was used as k counter and ended at 0!
    # We must save `rcx` pointer in `rbp` (which I did: `movq %rcx, %rbp`).
    # So at end of loop:
    addq $32, %rbp               # Wait, rbp now points to next block.
    movq %rbp, %rcx              # Save it back to rcx.
    
    jmp .Lloop_j_vec
    
.Lloop_j_scalar:
    testq %rax, %rax
    jle .Lnext_i                 # If no remainder, go to next i
    
    # Scalar body
    # Load B[i][j]
    vmovsd (%rcx), %xmm1
    
    # Setup k ptrs
    movq %rbx, %rdx
    incq %rdx
    imulq %r10, %rdx
    leaq (%rdx, %rbx, 8), %rdx
    addq %r12, %rdx
    
    movq %rbx, %rax
    incq %rax
    imulq %r11, %rax
    leaq (%rax, %r15, 8), %rax
    addq %r8, %rax
    
    movq %r13, %rbp
    subq %rbx, %rbp
    decq %rbp
    
    testq %rbp, %rbp
    jle .Lk_scalar_done
.Lk_loop_scalar:
    vmovsd (%rdx), %xmm2
    vmulsd (%rax), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    
    addq %r10, %rdx
    addq %r11, %rax
    
    decq %rbp
    jnz .Lk_loop_scalar
    
.Lk_scalar_done:
    # Multiply by alpha
    vmulsd %xmm0, %xmm1, %xmm1
    
    # Store
    vmovsd %xmm1, (%rcx)
    
    # Advance j
    incq %r15
    addq $8, %rcx
    
    jmp .Lloop_j_scalar

.Lnext_i:
    incq %rbx
    jmp .Lloop_i

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
