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

    # rdi = tsteps (keep), rsi = n, rdx = A, rcx = B
    leaq (%rsi,%rsi,8), %rax        # 9*n (just for scale)
    imulq %rsi, %rax                # 9*n*n
    leaq (%rax,%rax,8), %r15        # 80*n*n  -> wrong, recompute
    # Actually want: r15 = 8*n*n  (bytes per i-plane)
    movq %rsi, %rax
    imulq %rsi, %rax                # n*n
    shlq $3, %rax                   # 8*n*n
    movq %rax, %r15

    # r15 = 8*n*n (plane stride)

    # rdi = 2*tsteps
    leaq (%rdi,%rdi), %rdi

    vbroadcastsd point125(%rip), %ymm15

.Lhalf_step_loop:
    # i from 1 to n-2
    movq $1, %r8
.Li_loop:
    cmpq $-2, %rsi # n-2
    leaq -2(%rsi), %rax
    cmpq %rax, %r8
    jg .Ldone_i

    # j from 1 to n-2
    movq $1, %r9
.Lj_loop:
    leaq -2(%rsi), %rax
    cmpq %rax, %r9
    jg .Ldone_j

    # base index for (i,j,0)
    movq %r8, %rax         # i
    imulq %rsi, %rax       # i*n
    addq %r9, %rax         # i*n + j
    imulq %rsi, %rax       # (i*n + j)*n
    shlq $3, %rax          # byte offset

    # rax = source base offset
    leaq (%rdx,%rax), %rax       # source line ptr (i,j,0)
    leaq (%rcx,%rax), %r14       # but r14 = dest base offset must be offset + dest
    # fix: compute source and dest separately
    movq %rdx, %r13
    addq %rax, %r13             # source = A + offset
    movq %rcx, %r14
    addq %rax, %r14             # dest = B + offset

    # rbx = source - r15 (i-1 plane)
    movq %r13, %rbx
    subq %r15, %rbx
    # rbp = source + r15 (i+1)
    movq %r13, %rbp
    addq %r15, %rbp

    # r12 = source - 8*n (j-1)
    movq %r13, %r12
    movq %rsi, %rax
    shlq $3, %rax
    subq %rax, %r12
    # r13 already j+1? No, r13 was source base; we need j+1 line
    movq %r13, %r11
    addq %rax, %r11             # r11 = source + 8*n (j+1)
    # use r13 as source base, r11 as j+1

    # k vector part: k from 1 while k < r11_end
    leaq -2(%rsi), %rax         # n-2
    movq %rax, %r10             # current k
    movq $1, %r10               # k
    leaq -2(%rsi), %rax
    andq $-4, %rax
    addq $1, %rax               # r11 = 1 + ((n-2)&-4)  (vector end)
    movq %rax, %r11

.Lk_vector:
    cmpq %r11, %r10
    jge .Lk_scalar_setup

    # load 4 doubles at k
    vmovupd (%r13,%r10,8), %ymm0     # center
    vmovupd (%rbp,%r10,8), %ymm1     # i+1
    vmovupd (%rbx,%r10,8), %ymm2     # i-1
    vmovupd (%r11? no - careful) 
    # Actually r11 is used as loop end; we need j+1 line ptr still in r11? r11 was overwritten.
    # Fix: j+1 line in r13? No.
    # We'll use r12 = j-1, and r13 = source base, but j+1 ptr must be saved.
    # Let's save j+1 ptr in rbp? No, rbp was i+1.
    # Need extra register: we have r15 plane stride, r12 j-1, r11 j+1
    # We overwrote r11 with loop end. Fine, we'll compute j+1 on the fly.
    # Use register r10 as k, and recompute j+1 base: source base + 8*n
    # But we have source base in r13. So we can add (8*n) to r13 temporarily?
    # Better: use r12 for j-1, and compute j+1 as r13 + (8*n)
    # We need 8*n in a register. Use r15? that's plane stride. 
    # Use r15 as 8*n*n, not 8*n. So we need a separate reg.
    # We have r11 free for j+1 ptr now.
    # So set r11 = r13 + 8*n before loop.
    # Let's do that.

    # Before vector loop we set:
    # r12 = source - 8*n (j-1)
    # r11 = source + 8*n (j+1)
    # and rbx/rbp for i-1/i+1 stays.
    # So quad:

    # Let's set r12 = source - 8*n
    # r11 = source + 8*n
    # but r11 was used for loop end. Use r10 for k and r11 for loop end.
    # We'll keep r11 as j+1 pointer and use another reg (say r14) for loop end?
    # r14 is destination pointer – can be changed after? We need dest line but can recompute each store.
    # It is simpler to keep r11 as j+1 pointer and use r10 as k, and use a local variable for loop end? No.
    # Use r14 as loop end and keep r11 as j+1. r14 will be restored after loop.

    # So at loop start:
    # r13 = source line
    # r14 = dest line
    # rbx = source - r15 (i-1)
    # rbp = source + r15 (i+1)
    # r12 = source - 8*n (j-1)
    movq %r13, %rax
    addq %rsi, %rax
    shlq $3, %rax                # 8*n
    movq %r13, %r11
    addq %rax, %r11              # r11 = source + 8*n (j+1)

    # compute vector end
    movq %rsi, %rax
    subq $2, %rax
    andq $-4, %rax
    addq $1, %rax
    movq %rax, %r10              # save vector end in r10? But r10 is k. Save elsewhere.
    # Use r14 as temp? r14 is dest. We'll just use r10 as k, but vector end must be kept.
    # Let's use r13 as temporary? No.
    # We'll put vector end in r9? r9 is j! We'll need j later. We'll push/pop? Too messy.
    # Better: just use a separate register: we have r15 plane, rbx, rbp, r12, r11, r10, r9, r8.
    # r9 is j. We need r9 later, but we can recompute j? Not.
    # Use r14 for vector end, then restore dest ptr from source? dest = source + (rcx-rdx)? But swap.
    # Easier: we can loop scalar for simplicity. The plan said vector but this is getting complicated.
    # I'll implement a fully scalar loop to avoid register pressure bugs. The plan allows scalar.
    
    # We restart with a simpler scalar implementation.

    # Jump to scalar implementation.

    jmp .Lscalar_only

.Ldone_j:
    incq %r8
    jmp .Li_loop
.Ldone_i:
    # swap pointers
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

.Lscalar_only:
    # restart loops fully scalar
    movq $1, %r8
.scalar_i_loop:
    leaq -2(%rsi), %rax
    cmpq %rax, %r8
    jg .done_scalar

    movq $1, %r9
.scalar_j_loop:
    leaq -2(%rsi), %rax
    cmpq %rax, %r9
    jg .next_i

    # compute base offset
    movq %r8, %rax
    imulq %rsi, %rax
    addq %r9, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    leaq (%rdx,%rax), %r13   # source
    leaq (%rcx,%rax), %r14   # dest

    # i-1, i+1
    movq %r13, %rbx
    subq %r15, %rbx
    movq %r13, %rbp
    addq %r15, %rbp
    # j-1, j+1
    movq %rsi, %rax
    shlq $3, %rax
    movq %r13, %r12
    subq %rax, %r12
    movq %r13, %r11
    addq %rax, %r11

    movq $1, %r10
.scalar_k_loop:
    leaq -1(%rsi), %rax
    cmpq %rax, %r10
    jge .next_j

    # compute c = A[i][j][k]
    movsd (%r13,%r10,8), %xmm0       # c
    movsd (%rbp,%r10,8), %xmm1       # A[i+1][j][k]
    movsd (%rbx,%r10,8), %xmm2       # A[i-1][j][k]
    movsd (%r12,%r10,8), %xmm3       # A[i][j-1][k]
    movsd (%r11,%r10,8), %xmm4       # A[i][j+1][k]
    movsd 8(%r13,%r10,8), %xmm5      # A[i][j][k+1]
    movsd -8(%r13,%r10,8), %xmm6     # A[i][j][k-1]

    # d_i = A[i+1] - 2c + A[i-1]
    movsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    movsd %xmm0, %xmm8
    addsd %xmm0, %xmm8
    subsd %xmm8, %xmm7      # d_i

    # d_j = A[i][j+1] - 2c + A[i][j-1]
    movsd %xmm4, %xmm8
    addsd %xmm3, %xmm8
    movsd %xmm0, %xmm9
    addsd %xmm0, %xmm9
    subsd %xmm9, %xmm8      # d_j

    # d_k = A[i][j][k+1] - 2c + A[i][j][k-1]
    movsd %xmm5, %xmm9
    addsd %xmm6, %xmm9
    movsd %xmm0, %xmm10
    addsd %xmm0, %xmm10
    subsd %xmm10, %xmm9     # d_k

    # result = c + 0.125*(d_i + d_j + d_k)
    addsd %xmm8, %xmm7
    addsd %xmm9, %xmm7
    mulsd %xmm15, %xmm7
    addsd %xmm0, %xmm7

    movsd %xmm7, (%r14,%r10,8)

    incq %r10
    jmp .scalar_k_loop

.next_j:
    incq %r9
    jmp .scalar_j_loop

.next_i:
    incq %r8
    jmp .scalar_i_loop

.done_scalar:
    # swap and continue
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
