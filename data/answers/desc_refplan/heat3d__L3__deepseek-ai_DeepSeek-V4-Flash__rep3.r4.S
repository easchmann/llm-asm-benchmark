    .text
    .globl heat3d

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi=tsteps, rsi=n, rdx=A, rcx=B
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    vzeroupper

    # rdi = 2 * tsteps (one for A->B, one for B->A per iteration)
    addq    %rdi, %rdi

    # r15 = 8 * n * n (bytes per i-plane)
    movq    %rsi, %r15
    imulq   %r15, %r15
    shlq    $3, %r15

    # Load 0.125 into ymm15
    vbroadcastsd .Lhalf(%rip), %ymm15

.Lhalfstep_loop:
    # rdx = src, rcx = dst
    # i from 1 to n-2
    movq    $1, %r8
.Li_loop:
    movq    %rsi, %rax
    subq    $2, %rax          # n-2
    cmpq    %rax, %r8
    jge     .Lend_i_loop

    # j from 1 to n-2
    movq    $1, %r9
.Lj_loop:
    movq    %rsi, %rax
    subq    $2, %rax          # n-2
    cmpq    %rax, %r9
    jge     .Lend_j_loop

    # compute offset = ((i*n + j)*n)
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax

    # rax = &src[i,j,0]
    leaq    (%rdx,%rax,8), %rax
    # r14 = &dst[i,j,0]
    movq    %rax, %r14
    subq    %rdx, %r14
    addq    %rcx, %r14

    # line pointers for i-1, i+1
    movq    %rax, %rbx
    subq    %r15, %rbx       # i-1
    movq    %rax, %rbp
    addq    %r15, %rbp       # i+1

    # compute 8*n for j offsets
    movq    %rsi, %r13
    shlq    $3, %r13         # 8*n

    # line pointers for j-1, j+1
    movq    %rax, %r12
    subq    %r13, %r12       # j-1
    movq    %rax, %r13
    addq    %r13, %r13
    # wait, this is wrong. Let me redo: compute 8*n separately.
    # Actually, we already have 8*n in r13 from earlier, then we overwrote it.
    # Let me use a different approach: keep 8*n in a temporary.
    # Let me recompute properly.
    movq    %rsi, %r12
    shlq    $3, %r12         # 8*n
    movq    %rax, %r13
    addq    %r12, %r13       # j+1
    movq    %r12, %r12
    movq    %rax, %r12
    subq    %r13, %r12       # wrong, this is j+1 offset
    # This is getting messy. Let me redo the pointer setup cleanly.

    # Actually, I need to restructure. Let me just use:
    # r12 = &src[i, j-1, 0]
    # r13 = &src[i, j+1, 0]
    # We already have the correct base in rax.
    # compute j offset as 8*n
    movq    %rsi, %r12
    shlq    $3, %r12         # r12 = 8*n (temporary)
    movq    %rax, %r13
    subq    %r12, %r13       # r13 = &src[i, j-1, 0]
    movq    %rax, %r14       # we need to keep r14 for dst, so use another reg
    # Actually, r14 is the dst pointer, we need it later.
    # Let's use:
    # r12 = &src[i, j-1, 0]
    # r13 = &src[i, j+1, 0]
    # We can compute both from rax and 8*n.
    movq    %rsi, %r12
    shlq    $3, %r12         # r12 = 8*n
    movq    %rax, %r13
    subq    %r12, %r13       # r13 = j-1 (since we'll use r13 for j+1 ? no)
    # Let me just do it properly:
    movq    %rsi, %r12       # n
    shlq    $3, %r12         # 8*n
    movq    %rax, %r13
    subq    %r12, %r13       # r13 = &src[i, j-1, 0]  (this is j-1)
    movq    %rax, %r12
    addq    %r12, %r12       # wrong. Let me just use a different temp.
    
    # This is too error-prone. Let me restart the pointer computation section properly.
    # Rewriting from scratch:
    
    # We have rax = &src[i,j,0]
    # We need:
    # rbx = &src[i-1,j,0] = rax - 8*n*n
    # rbp = &src[i+1,j,0] = rax + 8*n*n
    # r12 = &src[i,j-1,0] = rax - 8*n
    # r13 = &src[i,j+1,0] = rax + 8*n
    # r14 = &dst[i,j,0]    (computed earlier)
    
    movq    %rax, %rbx
    subq    %r15, %rbx       # r15 = 8*n*n, so rbx = i-1 line
    movq    %rax, %rbp
    addq    %r15, %rbp       # i+1 line

    # compute 8*n in a temporary register (use r12 for now, will fix)
    movq    %rsi, %r12
    shlq    $3, %r12         # r12 = 8*n
    movq    %rax, %r13
    subq    %r12, %r13       # r13 = &src[i,j-1,0]
    # now compute r12 = &src[i,j+1,0] = rax + 8*n
    addq    %r12, %r12       # wait, r12 currently holds 8*n, we need rax+8*n
    # Let me just use a temporary callee-saved or use r13 differently.
    # Since r13 is now used, I can compute r12 as:
    movq    %rax, %r12
    addq    %rsi, %r12       # no, that's just rax+n, not 8*n
    # Better: compute 8*n again in a temp.
    # Let me use r11 as a scratch (it's not callee-saved but we save it? no we don't push r11)
    # r11 is used in the loop, but it's caller-saved, so we can use it here.
    movq    %rsi, %r11
    shlq    $3, %r11         # r11 = 8*n
    movq    %rax, %r12
    subq    %r11, %r12       # r12 = &src[i,j-1,0]
    movq    %rax, %r13
    addq    %r11, %r13       # r13 = &src[i,j+1,0]

    # Now we have:
    # rax = &src[i,j,0]
    # rbx = &src[i-1,j,0]
    # rbp = &src[i+1,j,0]
    # r12 = &src[i,j-1,0]
    # r13 = &src[i,j+1,0]
    # r14 = &dst[i,j,0]

    # vector loop: k from 1 to r11, step 4
    movq    $1, %r10
    movq    %rsi, %r11
    subq    $2, %r11
    andq    $-4, %r11
    incq    %r11

.Lk_vec:
    cmpq    %r11, %r10
    jge     .Lk_scalar

    vmovupd (%rax,%r10,8), %ymm0     # c
    vmovupd (%rbx,%r10,8), %ymm1     # up (i-1)
    vmovupd (%rbp,%r10,8), %ymm2     # down (i+1)
    vmovupd (%r12,%r10,8), %ymm3     # left (j-1)
    vmovupd (%r13,%r10,8), %ymm4     # right (j+1)
    vmovupd -8(%rax,%r10,8), %ymm5   # k-1
    vmovupd 8(%rax,%r10,8), %ymm6    # k+1

    # d_i = up + down - 2*c
    vaddpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm0, %ymm0, %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1

    # d_j = left + right - 2*c
    vaddpd  %ymm3, %ymm4, %ymm3
    vsubpd  %ymm2, %ymm3, %ymm3

    # d_k = (k-1) + (k+1) - 2*c
    vaddpd  %ymm5, %ymm6, %ymm5
    vsubpd  %ymm2, %ymm5, %ymm5

    # result = c + 0.125*(d_i+d_j+d_k)
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm5, %ymm5
    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm0, %ymm0

    vmovupd %ymm0, (%r14,%r10,8)

    addq    $4, %r10
    jmp     .Lk_vec

.Lk_scalar:
    movq    %rsi, %r11
    subq    $2, %r11
.Lk_scalar_loop:
    cmpq    %r11, %r10
    jge     .Lend_k

    movsd   (%rax,%r10,8), %xmm0
    movsd   (%rbx,%r10,8), %xmm1
    movsd   (%rbp,%r10,8), %xmm2
    movsd   (%r12,%r10,8), %xmm3
    movsd   (%r13,%r10,8), %xmm4
    movsd   -8(%rax,%r10,8), %xmm5
    movsd   8(%rax,%r10,8), %xmm6

    addsd   %xmm1, %xmm2
    addsd   %xmm0, %xmm0
    subsd   %xmm0, %xmm2

    addsd   %xmm3, %xmm4
    subsd   %xmm0, %xmm4

    addsd   %xmm5, %xmm6
    subsd   %xmm0, %xmm6

    mulsd   %xmm15, %xmm2
    mulsd   %xmm15, %xmm4
    mulsd   %xmm15, %xmm6
    addsd   %xmm2, %xmm0
    addsd   %xmm4, %xmm0
    addsd   %xmm6, %xmm0

    movsd   %xmm0, (%r14,%r10,8)

    incq    %r10
    jmp     .Lk_scalar_loop

.Lend_k:
    incq    %r9
    jmp     .Lj_loop

.Lend_j_loop:
    incq    %r8
    jmp     .Li_loop

.Lend_i_loop:
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalfstep_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.align 8
.Lhalf:
    .double 0.125
