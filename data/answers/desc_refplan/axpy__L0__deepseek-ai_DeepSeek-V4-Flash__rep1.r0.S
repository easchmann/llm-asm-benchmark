.section .text
.globl axpy
axpy:
    // rdi = n, rsi = x, rdx = y, xmm0 = a
    vbroadcastsd %xmm0, %ymm0      // broadcast a to all 4 lanes

    // rax = n & -4  (n rounded down to a multiple of 4)
    movq %rdi, %rax
    andq $-4, %rax

    xorl %ecx, %ecx                // i = 0

    // Vector loop: for (i = 0; i < rax; i += 4)
.Lvector_loop:
    cmpq %rax, %rcx
    jge .Lscalar_loop

    vmovupd (%rsi,%rcx,8), %ymm1   // load x[i..i+3]
    vmulpd %ymm0, %ymm1, %ymm1     // a * x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm2   // load y[i..i+3]
    vaddpd %ymm2, %ymm1, %ymm1     // + y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)   // store back

    addq $4, %rcx
    jmp .Lvector_loop

.Lscalar_loop:
    cmpq %rdi, %rcx
    jge .Ldone

    vmovsd (%rsi,%rcx,8), %xmm1    // load x[i]
    vmulsd %xmm0, %xmm1, %xmm1     // a * x[i]
    vaddsd (%rdx,%rcx,8), %xmm1, %xmm1 // + y[i]
    vmovsd %xmm1, (%rdx,%rcx,8)    // store back

    incq %rcx
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    ret
