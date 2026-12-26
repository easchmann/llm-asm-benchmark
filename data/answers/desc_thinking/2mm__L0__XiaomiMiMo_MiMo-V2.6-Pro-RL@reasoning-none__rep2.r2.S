.globl mm2
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $56, %rsp

    /* args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta, r8=tmp, r9=A
       stack: B at [rsp+104], C at [rsp+112], D at [rsp+120]
    */

    movq %rdi, 0(%rsp)    /* ni */
    movq %rsi, 8(%rsp)    /* nj */
    movq %rdx, 16(%rsp)   /* nk */
    movq %rcx, 24(%rsp)   /* nl */
    vmovsd %xmm0, 32(%rsp)   /* alpha */
    vmovsd %xmm1, 40(%rsp)   /* beta */
    movq %r8, 48(%rsp)    /* tmp */
    /* A in r9 -- save it */
    /* We ran out of space. Let's use 64 bytes. */
    
Let me just use the proper stack layout. Let's count:

6 pushes = 48 bytes
then stack args at original_rsp+8. After subq $N, %rsp, they are at rsp+(48+N)+8 = rsp+(N+56).

I want to store: ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D = 11 values * 8 = 88 bytes.

So `subq $88, %rsp` (or round up to 96 for alignment).

Stack args at rsp+48+88+8 = rsp+144 (B), rsp+152 (C), rsp+160 (D) if subq $88.

Actually 6 pushes = 48, subq $96 → args at rsp+48+96+8 = rsp+152. Let me use 96.

Layout:
rsp+0: ni
rsp+8: nj
rsp+16: nk
rsp+24: nl
rsp+32: alpha
rsp+40: beta
rsp+48: tmp
rsp+56: A
rsp+64: B
rsp+72: C
rsp+80: D

6 pushes (48 bytes) + subq $96 → total 144 bytes before original stack args.
Stack args: B at rsp+48+96+8=rsp+152? Wait.

Original rsp before pushes: call_instruction pushed return address → at entry rsp+0 = return address, rsp+8 = first stack arg (B), rsp+16 = C, rsp+24 = D.

After 6 pushes (48 bytes): rsp decreased by 48. B now at rsp+48+8=rsp+56, C at rsp+64, D at rsp+72.

After subq $96: rsp decreased by 96. B now at rsp+96+56=rsp+152, C at rsp+160, D at rsp+168.

