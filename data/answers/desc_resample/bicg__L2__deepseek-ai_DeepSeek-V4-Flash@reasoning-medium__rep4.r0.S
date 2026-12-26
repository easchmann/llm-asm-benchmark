    .arch x86-64
    .arch .avx
    .arch .avx2

    .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx          # m
    movq %rsi, %r12          # n
    movq %rdx, %r13          # A row pointer
    movq %rcx, %r14          # s
    movq %r8, %r15           # q
    movq %r9, %rsi           # p
    movq 16(%rbp), %rdx      # r

    # Zero s[0..m-1]
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %ecx, %ecx
.Lzero_s:
    cmpq %rbx, %rcx
    jge .Lzero_s_done
    vmovsd %xmm0, (%r14,%rcx,8)
    incq %rcx
    jmp .Lzero_s
.Lzero_s_done:

    xorl %edi, %edi          # i = 0

.Lrow_loop:
    cmpq %r12, %rdi
    jge .Ldone

    vbroadcastsd (%rdx,%rdi,8), %ymm0   # ri broadcast
    vxorpd %ymm1, %ymm1, %ymm1          # qacc = 0
    xorl %ecx, %ecx                      # j = 0

.Lrow_vec:
    leaq 4(%rcx), %r8
    cmpq %rbx, %r8
    jg .Lrow_after_vec

    vmovupd (%r13,%rcx,8), %ymm2        # A[i][j..j+3]
    vmovupd (%r14,%rcx,8), %ymm3        # s[j..j+3]
    vmulpd %ymm2, %ymm0, %ymm4          # ri * A[i][j]
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rcx,8)

    vmovupd (%rsi,%rcx,8), %ymm5        # p[j..j+3]
    vmulpd %ymm2, %ymm5, %ymm6          # A[i][j] * p[j]
    vaddpd %ymm6, %ymm1, %ymm1

    addq $4, %rcx
    jmp .Lrow_vec

.Lrow_after_vec:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm1, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

.Lrow_tail:
    cmpq %rbx, %rcx
    jge .Lrow_tail_done

    vmovsd (%r13,%rcx,8), %xmm3         # aval
    vmovsd (%r14,%rcx,8), %xmm4
    vmulsd %xmm3, %xmm0, %xmm5          # aval * ri
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rcx,8)

    vmovsd (%rsi,%rcx,8), %xmm5         # p[j]
    vmulsd %xmm3, %xmm5, %xmm5          # aval * p[j]
    vaddsd %xmm5, %xmm2, %xmm2

    incq %rcx
    jmp .Lrow_tail

.Lrow_tail_done:
    vmovsd %xmm2, (%r15,%rdi,8)         # q[i] = qrow

    leaq (%r13,%rbx,8), %r13            # next A row
    incq %rdi
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
