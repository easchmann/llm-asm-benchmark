// prefix_sum(long n, const long *a, long *out)
// System V AMD64 ABI: rdi = n, rsi = a, rdx = out
// Inclusive prefix sum of 64-bit signed integers.

        .globl  prefix_sum
        .type   prefix_sum, @function

        .section .rodata
        .p2align 5
.Lmask_l0:
        .quad   0, -1, -1, -1           // keep lanes 1,2,3; zero lane 0
.Lmask_l01:
        .quad   0, 0, -1, -1            // keep lanes 2,3;   zero lanes 0,1

        .text
        .p2align 4
prefix_sum:
        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rdi, %r8
        shrq    $2, %r8                 // r8  = n / 4   (vector iteration count)
        movq    %rdi, %r9
        andq    $3, %r9                 // r9  = n & 3   (scalar tail count)

        vpxor   %ymm0, %ymm0, %ymm0    // ymm0 = broadcast running total (starts 0)
        vmovdqu .Lmask_l0(%rip),  %ymm6
        vmovdqu .Lmask_l01(%rip), %ymm7

        testq   %r8, %r8
        jz      .Ltail

.Lvec_loop:
        vmovdqu (%rsi), %ymm1          // ymm1 = (x0, x1, x2, x3)
        addq    $32, %rsi

        // Kogge-Stone step 1: add shift-right-by-1-lane (zero in lane 0)
        //   want (0, ymm1[0], ymm1[1], ymm1[2])
        vpermq  $0x90, %ymm1, %ymm2    // (ymm1[0], ymm1[0], ymm1[1], ymm1[2])
        vpand   %ymm6, %ymm2, %ymm2    // (0,       ymm1[0], ymm1[1], ymm1[2])
        vpaddq  %ymm1, %ymm2, %ymm1    // (x0, x0+x1, x1+x2, x2+x3)

        // Kogge-Stone step 2: add shift-right-by-2-lanes (zero in lanes 0,1)
        //   want (0, 0, ymm1[0], ymm1[1])
        vpermq  $0x40, %ymm1, %ymm2    // (ymm1[0], ymm1[0], ymm1[0], ymm1[1])
        vpand   %ymm7, %ymm2, %ymm2    // (0, 0, ymm1[0], ymm1[1])
        vpaddq  %ymm1, %ymm2, %ymm1    // (x0, x0+x1, x0+x1+x2, x0+x1+x2+x3)

        // Add broadcast running total and store output
        vpaddq  %ymm0, %ymm1, %ymm0    // ymm0 = (sum0, sum1, sum2, sum3) total-added
        vmovdqu %ymm0, (%rdx)
        addq    $32, %rdx

        // Update running total: broadcast the last lane (= new total)
        vpermq  $0xFF, %ymm0, %ymm0

        decq    %r8
        jnz     .Lvec_loop

.Ltail:
        testq   %r9, %r9
        jz      .Ldone

        vmovq   %xmm0, %rax            // extract running total into GPR
.Ltail_loop:
        addq    (%rsi), %rax
        addq    $8, %rsi
        movq    %rax, (%rdx)
        addq    $8, %rdx
        decq    %r9
        jnz     .Ltail_loop

.Ldone:
        ret

        .size   prefix_sum, .-prefix_sum
        .section .note.GNU-stack,"",@progbits
