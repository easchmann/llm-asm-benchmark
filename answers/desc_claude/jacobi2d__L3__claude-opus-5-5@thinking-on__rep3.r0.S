    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    leaq    0(,%rsi,8), %r8         # row stride in bytes
    movq    %r8, %rax
    negq    %rax                    # -stride
    leaq    -2(%rsi), %r15          # m = n-2 interior count
    vbroadcastsd .LC_02(%rip), %ymm0
    vmovsd  .LC_02(%rip), %xmm2

.Lt_loop:
    movl    $2, %ebx                # two passes: A->B, then B->A
.Lpass:
    leaq    8(%rdx,%r8), %r12       # src row 1, col 1
    leaq    8(%rcx,%r8), %r13       # dst row 1, col 1
    movq    %r15, %r14              # row counter
.Lrow:
    movq    %r12, %r9
    movq    %r13, %r10
    movq    %r15, %r11
    cmpq    $4, %r11
    jb      .Lscalar
.Lvec:
    vmovupd (%r9), %ymm1            # center
    vaddpd  -8(%r9), %ymm1, %ymm1   # + left
    vaddpd  8(%r9), %ymm1, %ymm1    # + right
    vaddpd  (%r9,%r8), %ymm1, %ymm1 # + down
    vaddpd  (%r9,%rax), %ymm1, %ymm1# + up
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r10)
    addq    $32, %r9
    addq    $32, %r10
    subq    $4, %r11
    cmpq    $4, %r11
    jae     .Lvec
.Lscalar:
    testq   %r11, %r11
    jz      .Lrow_done
.Lsc_loop:
    vmovsd  (%r9), %xmm1
    vaddsd  -8(%r9), %xmm1, %xmm1
    vaddsd  8(%r9), %xmm1, %xmm1
    vaddsd  (%r9,%r8), %xmm1, %xmm1
    vaddsd  (%r9,%rax), %xmm1, %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10)
    addq    $8, %r9
    addq    $8, %r10
    decq    %r11
    jnz     .Lsc_loop
.Lrow_done:
    addq    %r8, %r12
    addq    %r8, %r13
    decq    %r14
    jnz     .Lrow

    xchgq   %rdx, %rcx              # swap roles of src/dst
    decl    %ebx
    jnz     .Lpass

    decq    %rdi
    jnz     .Lt_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align  8
.LC_02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
