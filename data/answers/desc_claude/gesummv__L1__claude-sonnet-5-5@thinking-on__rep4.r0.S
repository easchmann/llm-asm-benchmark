    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
    xorl %eax, %eax                  # i = 0
    movq %rdi, %r11
    shlq $3, %r11                    # row stride in bytes
.Lrow:
    cmpq %rdi, %rax
    jge .Ldone
    vxorpd %ymm2, %ymm2, %ymm2       # acc A
    vxorpd %ymm3, %ymm3, %ymm3       # acc B
    xorl %r10d, %r10d                # j = 0
.Lvec:
    leaq 4(%r10), %rbx_dummy
