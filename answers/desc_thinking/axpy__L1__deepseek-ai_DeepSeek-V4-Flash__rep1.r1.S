.globl axpy
.type axpy, @function

axpy:
    // System V AMD64 calling convention:
    //   rdi = n (long)
    //   xmm0 = a (double)
    //   rsi = x (const double*)
    //   rdx = y (double*)

    // Save callee-saved registers
    push %rbx
    push %r12
    push %r13

    // Copy arguments to usable registers
    mov %rdi, %rcx          // rcx = n
    mov %rsi, %r8           // r8  = x
    mov %rdx, %r9           // r9  = y

    // Broadcast a into all lanes of ymm1 (4 doubles)
    vbroadcastsd %xmm0, %ymm1

    // Vector loop counter: r10 = n / 4
    xor %eax, %eax          // i = 0
    mov %rcx, %r10
    shr $2, %r10            // r10 = n / 4

    test %r10, %r10
    jz .Lscalar_remainder

.Lvector_loop:
    // Load 4 doubles from x and y
    vmovupd (%r8,%rax,8), %ymm2   // x[i..i+3]
    vmovupd (%r9,%rax,8), %ymm3   // y[i..i+3]

    vmulpd %ymm1, %ymm2, %ymm2    // a * x[i..i+3]
    vaddpd %ymm3, %ymm2, %ymm2    // a*x + y

    vmovupd %ymm2, (%r9,%rax,8)   // store back

    add $4, %rax
    dec %r10
    jnz .Lvector_loop

.Lscalar_remainder:
    // remainder = n % 4
    mov %rcx, %r11
    and $3, %r11
    test %r11, %r11
    jz .Ldone

.Lscalar_loop:
    movsd (%r8,%rax,8), %xmm2   // x[i]
    mulsd %xmm0, %xmm2          // a * x[i]
    addsd (%r9,%rax,8), %xmm2   // + y[i]
    movsd %xmm2, (%r9,%rax,8)   // store

    inc %rax
    dec %r11
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    pop %r13
    pop %r12
    pop %rbx
    ret
.size axpy, .-axpy
