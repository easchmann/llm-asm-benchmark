    .text
    .globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# A: n x m row-major, s,p: m, q,r: n
bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments
    movq    %rdi, %rbx          # m
    movq    %rsi, %r12          # n
    movq    %rdx, %r13          # A (moving pointer)
    movq    %rcx, %r14          # s
    movq    %r9, %r15           # p
    movq    16(%rbp), %r10      # r (stack slot: 8 for ret + 8 for rbp + 8? Actually after pushing rbp, the stack is: [ret, rbp, rbx, r12, r13, r14, r15]. The original arg r is at 8(%rbp) if we did push rbp and mov rbp, but we also pushed 5 more, so it's 8 + 5*8 = 48? Let's calculate:
    # At entry: rsp points to ret. ret = 0(%rsp). Then we push rbp -> rsp-8, so ret at 8(%rsp), rbp at 0(%rsp). Then we push 5 more -> each 8, so original stack offset for r = 8 + 5*8 = 48 from current rsp. But we set rbp to old rsp, so rbp points to old rsp, after pushes we have old rsp = rbp, so ret at 8(%rbp), r at 16(%rbp) (since we pushed 5 after rbp? Actually we did push rbp, then mov rbp, then push others, so rbp points to the same place as after push rbp, so r is at 8(%rbp) (the ret address is at 8(%rbp) and r is at 16(%rbp) – let's confirm: 
    # At entry: rsp points to ret. We push rbp: rsp -= 8, rbp = rsp. Now rbp points to where we stored the old rbp. ret is at 8(%rbp). Then we push 5 regs, each decreases rsp but rbp unchanged. So r (the 7th arg) is at 16(%rbp) because stack layout: [rbp] old rbp, [rbp+8] ret, [rbp+16] first stack arg (which is r). So yes, 16(%rbp).
    # So loading r is correct.

    # We'll also need q pointer. The 5th arg is in %r8 but we'll use %r8 as index later. Save it on stack.
    movq    %r8, -8(%rbp)       # store q pointer

    # Zero out s[0..m-1]
    xorl    %ecx, %ecx
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rbx, %r11
    shrq    $2, %r11
    testq   %r11, %r11
    je      .Lzero_scalar
.Lzero_vec_loop:
    vmovupd %ymm0, (%r14,%rcx,8)
    addq    $4, %rcx
    decq    %r11
    jnz     .Lzero_vec_loop
.Lzero_scalar:
    movq    %rbx, %r11
    andq    $3, %r11
    testq   %r11, %r11
    je      .Lzero_done
.Lzero_scalar_loop:
    movsd   %xmm0, (%r14,%rcx,8)
    incq    %rcx
    decq    %r11
    jnz     .Lzero_scalar_loop
.Lzero_done:

    # row byte stride = m*8
    movq    %rbx, %rax
    shlq    $3, %rax
    movq    %rax, %r11

    # Outer loop over rows
    xorl    %r9d, %r9d          # i = 0
.Lrow_loop:
    cmpq    %r12, %r9
    jge     .Ldone

    # r[i]
    movq    %r10, %rax
    movq    %r9, %rcx
    imulq   $8, %rcx, %rcx
    movsd   (%rax,%rcx), %xmm8

    # reset row sum
    vxorpd  %ymm0, %ymm0, %ymm0

    # pointers for this row
    movq    %r13, %rdx          # row_A
    movq    %r15, %rdi          # p_ptr
    movq    %r14, %rsi          # s_ptr

    # vector loop: j=0; j+4 <= m
    movq    %rbx, %rcx
    subq    $4, %rcx
    js      .Lremainder

    xorl    %r8d, %r8d          # j = 0
.Lvec_loop:
    vmovupd (%rdx,%r8,8), %ymm1
    vmovupd (%rdi,%r8,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vbroadcastsd %xmm8, %ymm4
    vmulpd  %ymm1, %ymm4, %ymm5
    vmovupd (%rsi,%r8,8), %ymm6
    vaddpd  %ymm6, %ymm5, %ymm6
    vmovupd %ymm6, (%rsi,%r8,8)

    addq    $4, %r8
    cmpq    %rcx, %r8
    jle     .Lvec_loop

.Lremainder:
    cmpq    %rbx, %r8
    jge     .Lrow_done

.Lscalar_loop:
    movsd   (%rdx,%r8,8), %xmm1
    movsd   (%rdi,%r8,8), %xmm2
    mulsd   %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    movsd   (%rsi,%r8,8), %xmm3
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%rsi,%r8,8)

    incq    %r8
    cmpq    %rbx, %r8
    jl      .Lscalar_loop

.Lrow_done:
    # reduce ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # store q[i]
    movq    -8(%rbp), %rax      # q pointer
    movq    %r9, %rcx
    imulq   $8, %rcx, %rcx
    movsd   %xmm0, (%rax,%rcx)

    # advance A row pointer
    addq    %r11, %r13

    incq    %r9
    jmp     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
