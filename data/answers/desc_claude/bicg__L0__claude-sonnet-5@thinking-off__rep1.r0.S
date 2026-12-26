/* call-id: 273875 */
.text
.globl bicg
.type bicg, @function

bicg:
    /* args:
       rdi = m
       rsi = n
       rdx = A
       rcx = s
       r8  = q
       r9  = p
       r (stack) = r array  -- need to fetch from stack
    */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* 7th argument "r" is on the stack at 8(%rsp) after pushes,
       but originally at 8(%rsp) before our pushes (return addr at 0).
       After 6 pushes (48 bytes) + return address (8 bytes) = 56 bytes offset. */
    movq 56(%rsp), %r15      /* r15 = r pointer */

    movq %rdi, %rbx          /* rbx = m */
    movq %rsi, %rbp          /* rbp = n */
    movq %rdx, %r12          /* r12 = A */
    movq %rcx, %r13          /* r13 = s */
    movq %r8,  %r14          /* r14 = q */
    /* r9 = p, keep in r9 */

    /* zero s[0..m-1] */
    xorq %rax, %rax
1:
    cmpq %rbx, %rax
    jge 2f
    movq $0, (%r13,%rax,8)
    incq %rax
    jmp 1b
2:

    xorq %r10, %r10          /* i = 0 */
outer:
    cmpq %rbp, %r10
    jge done

    movq $0, (%r14,%r10,8)   /* q[i] = 0.0 */

    /* compute row pointer: A + i*m*8 */
    movq %r10, %rax
    imulq %rbx, %rax
    leaq (%r12,%rax,8), %r11  /* r11 = row pointer */

    /* load r[i] into xmm0, broadcast */
    vmovsd (%r15,%r10,8), %xmm0
    vmovddup %xmm0, %xmm0     /* xmm0 = [r_i, r_i] */
    vxorpd %xmm1, %xmm1, %xmm1 /* accumulator for q[i] partial sum (scalar) */

    xorq %rcx, %rcx           /* j = 0 */

    movq %rbx, %rax
    andq $-4, %rax            /* rax = m rounded down to multiple of 4 */

    vxorpd %ymm2, %ymm2, %ymm2  /* accumulator vector for q sum */

inner_vec:
    cmpq %rax, %rcx
    jge inner_tail

    /* load A[i*m + j .. j+3] */
    vmovupd (%r11,%rcx,8), %ymm3

    /* s[j..j+3] += r_i * A[...] */
    vmovupd (%r13,%rcx,8), %ymm4
    vbroadcastsd (%r15,%r10,8), %ymm5
    vmulpd %ymm5, %ymm3, %ymm6
    vaddpd %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rcx,8)

    /* q[i] += A[...] * p[j..j+3] */
    vmovupd (%r9,%rcx,8), %ymm7
    vmulpd %ymm7, %ymm3, %ymm8
    vaddpd %ymm8, %ymm2, %ymm2

    addq $4, %rcx
    jmp inner_vec

inner_tail:
    cmpq %rbx, %rcx
    jge inner_done

    vmovsd (%r11,%rcx,8), %xmm3
    vmovsd (%r13,%rcx,8), %xmm4
    vmovsd (%r15,%r10,8), %xmm5
    vmulsd %xmm5, %xmm3, %xmm6
    vaddsd %xmm6, %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rcx,8)

    vmovsd (%r9,%rcx,8), %xmm7
    vmulsd %xmm7, %xmm3, %xmm8
    vaddsd %xmm8, %xmm1, %xmm1

    incq %rcx
    jmp inner_tail

inner_done:
    /* horizontal sum of ymm2 into xmm1 accumulator */
    vextractf128 $1, %ymm2, %xmm9
    vaddpd %xmm9, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1

    vmovsd (%r14,%r10,8), %xmm9
    vaddsd %xmm1, %xmm9, %xmm9
    vmovsd %xmm9, (%r14,%r10,8)

    incq %r10
    jmp outer

done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size bicg, .-bicg
