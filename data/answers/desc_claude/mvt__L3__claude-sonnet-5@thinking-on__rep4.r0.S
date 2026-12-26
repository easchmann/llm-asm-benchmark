/* call-id: 992348 */
.globl mvt
.text
mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    push %r12
    push %r13
    push %r14
    push %r15

    testq %rdi, %rdi
    jle .Ldone

    # ---- First loop: x1[i] += dot(A[i,:], y_1) ----
    xorq %r10, %r10            # i = 0
.Lrow_loop:
    cmpq %rdi, %r10
    jge .Lcol_loop_init

    movq %r10, %r11
    imulq %rdi, %r11           # r11 = i*n
    leaq (%r9,%r11,8), %r12    # r12 -> A[i*n]
    movq %rcx, %r13            # r13 -> y_1[0]

    xorq %r14, %r14            # j = 0
    vxorpd %ymm0, %ymm0, %ymm0 # accumulator
    movq %rdi, %rax
    andq $-4, %rax             # rax = n rounded down to multiple of 4

.Lrow_vec:
    cmpq %rax, %r14
    jge .Lrow_hsum
    vmovupd (%r12,%r14,8), %ymm1
    vmovupd (%r13,%r14,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $4, %r14
    jmp .Lrow_vec

.Lrow_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lrow_tail:
    cmpq %rdi, %r14
    jge .Lrow_store
    vmovsd (%r12,%r14,8), %xmm1
    vmovsd (%r13,%r14,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r14
    jmp .Lrow_tail

.Lrow_store:
    vmovsd (%rsi,%r10,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi,%r10,8)

    incq %r10
    jmp .Lrow_loop

    # ---- Second loop: x2[j] += A[i,j] * y_2[i] for all i,j ----
.Lcol_loop_init:
    xorq %r10, %r10            # i = 0
.Lcol_loop:
    cmpq %rdi, %r10
    jge .Ldone

    movq %r10, %r11
    imulq %rdi, %r11           # r11 = i*n
    leaq (%r9,%r11,8), %r12    # r12 -> A[i*n]
    vmovsd (%r8,%r10,8), %xmm0 # scalar = y_2[i]
    vbroadcastsd %xmm0, %ymm0

    xorq %r14, %r14            # j = 0
    movq %rdi, %rax
    andq $-4, %rax

.Lcol_vec:
    cmpq %rax, %r14
    jge .Lcol_tail
    vmovupd (%r12,%r14,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rdx,%r14,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r14,8)
    addq $4, %r14
    jmp .Lcol_vec

.Lcol_tail:
    cmpq %rdi, %r14
    jge .Lcol_next
    vmovsd (%r12,%r14,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%rdx,%r14,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx,%r14,8)
    incq %r14
    jmp .Lcol_tail

.Lcol_next:
    incq %r10
    jmp .Lcol_loop

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
