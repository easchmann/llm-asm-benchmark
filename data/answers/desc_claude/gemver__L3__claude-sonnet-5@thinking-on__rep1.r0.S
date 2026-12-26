/* gemver: x86-64 AT&T syntax, SSE2/AVX/AVX2 allowed, no AVX-512, no calls */

.text
.globl gemver
.type gemver, @function

gemver:
    /* Save callee-saved registers we use */
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    /* Incoming args:
       rdi = n
       xmm0 = alpha
       xmm1 = beta
       rsi = A
       rdx = u1
       rcx = v1
       r8  = u2
       r9  = v2
       stack: [rsp+56]=w [rsp+64]=x [rsp+72]=y [rsp+80]=z
       (offsets account for the 6 pushes above) */

    mov %rdi, %r15      /* n  */
    mov %rsi, %r10      /* A  */
    mov %rdx, %r11      /* u1 */
    mov %rcx, %r12      /* v1 */
    mov %r8,  %r13      /* u2 */
    mov %r9,  %r14      /* v2 */
    mov 56(%rsp), %rbx  /* w  */
    mov 64(%rsp), %rbp  /* x  */
    mov 72(%rsp), %rsi  /* y  */
    mov 80(%rsp), %rdi  /* z  */

    /* ---------------------------------------------------------
       Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
       --------------------------------------------------------- */
    xor %rax, %rax               /* i = 0 */
    test %r15, %r15
    jz step1_done
step1_outer:
    vmovsd (%r11,%rax,8), %xmm2  /* u1[i] */
    vmovsd (%r13,%rax,8), %xmm3  /* u2[i] */
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    mov %rax, %r8
    imul %r15, %r8                /* r8 = i*n */
    lea (%r10,%r8,8), %r9         /* row = A + i*n*8 */

    xor %rcx, %rcx
    mov %r15, %rdx
    and $-4, %rdx                 /* n rounded down to multiple of 4 */

step1_vec:
    cmp %rdx, %rcx
    jge step1_tail
    vmovupd (%r12,%rcx,8), %ymm4  /* v1[j..j+3] */
    vmovupd (%r14,%rcx,8), %ymm5  /* v2[j..j+3] */
    vmulpd %ymm2, %ymm4, %ymm4
    vmulpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd (%r9,%rcx,8), %ymm6
    vaddpd %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%r9,%rcx,8)
    add $4, %rcx
    jmp step1_vec

step1_tail:
    cmp %r15, %rcx
    jge step1_next
    vmovsd (%r12,%rcx,8), %xmm4
    vmovsd (%r14,%rcx,8), %xmm5
    vmulsd %xmm2, %xmm4, %xmm4
    vmulsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd (%r9,%rcx,8), %xmm6
    vaddsd %xmm4, %xmm6, %xmm6
    vmovsd %xmm6, (%r9,%rcx,8)
    inc %rcx
    jmp step1_tail

step1_next:
    inc %rax
    cmp %r15, %rax
    jl step1_outer
step1_done:

    /* ---------------------------------------------------------
       Step 2a: x[i] += z[i]
       --------------------------------------------------------- */
    xor %rax, %rax
    mov %r15, %rdx
    and $-4, %rdx
step2a_vec:
    cmp %rdx, %rax
    jge step2a_tail
    vmovupd (%rbp,%rax,8), %ymm4
    vmovupd (%rdi,%rax,8), %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rbp,%rax,8)
    add $4, %rax
    jmp step2a_vec
step2a_tail:
    cmp %r15, %rax
    jge step2a_done
    vmovsd (%rbp,%rax,8), %xmm4
    vmovsd (%rdi,%rax,8), %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%rbp,%rax,8)
    inc %rax
    jmp step2a_tail
step2a_done:

    /* ---------------------------------------------------------
       Step 2b: x[i] += beta * sum_j A[j][i] * y[j]
       Loop order: for j, for i  (A[j][*] is contiguous row)
       --------------------------------------------------------- */
    xor %rax, %rax               /* j = 0 */
step2_outer:
    cmp %r15, %rax
    jge step2_done
    vmovsd (%rsi,%rax,8), %xmm4  /* y[j] */
    vmulsd %xmm1, %xmm4, %xmm4   /* factor = beta*y[j] */
    vbroadcastsd %xmm4, %ymm4

    mov %rax, %r8
    imul %r15, %r8                /* r8 = j*n */
    lea (%r10,%r8,8), %r9         /* row = A + j*n*8 */

    xor %rcx, %rcx
    mov %r15, %rdx
    and $-4, %rdx
step2_vec:
    cmp %rdx, %rcx
    jge step2_tail
    vmovupd (%r9,%rcx,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vmovupd (%rbp,%rcx,8), %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rbp,%rcx,8)
    add $4, %rcx
    jmp step2_vec
step2_tail:
    cmp %r15, %rcx
    jge step2_next
    vmovsd (%r9,%rcx,8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vmovsd (%rbp,%rcx,8), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%rbp,%rcx,8)
    inc %rcx
    jmp step2_tail
step2_next:
    inc %rax
    jmp step2_outer
step2_done:

    /* ---------------------------------------------------------
       Step 3: w[i] += alpha * sum_j A[i][j] * x[j]
       --------------------------------------------------------- */
    xor %rax, %rax               /* i = 0 */
step3_outer:
    cmp %r15, %rax
    jge step3_done

    mov %rax, %r8
    imul %r15, %r8                /* r8 = i*n */
    lea (%r10,%r8,8), %r9         /* row = A + i*n*8 */

    vxorpd %ymm7, %ymm7, %ymm7    /* accumulator */
    xor %rcx, %rcx
    mov %r15, %rdx
    and $-4, %rdx
step3_vec:
    cmp %rdx, %rcx
    jge step3_vtail
    vmovupd (%r9,%rcx,8), %ymm5
    vmovupd (%rbp,%rcx,8), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm7, %ymm7
    add $4, %rcx
    jmp step3_vec
step3_vtail:
    vextractf128 $1, %ymm7, %xmm8
    vaddpd %xmm8, %xmm7, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7    /* xmm7[0] = horizontal sum */
step3_stail:
    cmp %r15, %rcx
    jge step3_sum_done
    vmovsd (%r9,%rcx,8), %xmm5
    vmovsd (%rbp,%rcx,8), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm7, %xmm7
    inc %rcx
    jmp step3_stail
step3_sum_done:
    vmulsd %xmm0, %xmm7, %xmm7     /* alpha * sum */
    vmovsd (%rbx,%rax,8), %xmm6
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, (%rbx,%rax,8)
    inc %rax
    jmp step3_outer
step3_done:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size gemver, .-gemver
