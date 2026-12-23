    .text
    .globl axpy
    .type axpy, @function
axpy:
    // Arguments:
    //   rdi = n (long)
    //   xmm0 = a (double)
    //   rsi = x (const double*)
    //   rdx = y (double*)

    // Using AVX (256-bit) for 4 doubles per iteration.
    // If n < 4, fall back to scalar.
    cmp $4, %rdi
    jl  .Lscalar

    // Vectorized loop with 4 doubles per iteration
    mov %rdi, %r8          // r8 = n
    xor %eax, %eax         // i = 0

.Lvector_loop:
    cmp $4, %r8            // while (remaining >= 4)
    jl  .Lvector_done

    vbroadcastsd %xmm0, %ymm1   // ymm1 = [a, a, a, a]

    vmovupd (%rsi,%rax,8), %ymm2    // load x[i..i+3]
    vmulpd %ymm1, %ymm2, %ymm2      // a * x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm3    // load y[i..i+3]
    vaddpd %ymm3, %ymm2, %ymm2      // a*x[i..i+3] + y[i..i+3]
    vmovupd %ymm2, (%rdx,%rax,8)    // store back to y

    add $4, %rax           // i += 4
    sub $4, %r8            // remaining -= 4
    jmp .Lvector_loop

.Lvector_done:
    mov %r8, %rdi          // n = remaining (tail size)
    // fall through to scalar loop for remaining elements

.Lscalar:
    test %rdi, %rdi
    jle .Ldone

.Lscalar_loop:
    movsd (%rsi), %xmm1    // load x[i]
    mulsd %xmm0, %xmm1     // a * x[i]
    addsd (%rdx), %xmm1    // + y[i]
    movsd %xmm1, (%rdx)    // store y[i]

    add $8, %rsi           // x++
    add $8, %rdx           // y++
    dec %rdi               // n--
    jnz .Lscalar_loop

.Ldone:
    vzeroupper             // clear upper YMM registers (best practice)
    ret
.size axpy, .-axpy
