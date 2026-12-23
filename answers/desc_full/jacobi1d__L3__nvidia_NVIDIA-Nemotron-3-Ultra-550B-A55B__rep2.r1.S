.section .text
.globl jacobi1d
.type jacobi1d, @function

.macro DO_PASS src dst
        mov \src, %r11                // p = src (points to src[0] for first left load)
        lea 8(\dst), %rax             // q = dst + 8 (points to dst[1] for first store)
        mov %rsi, %r10
        sub $6, %r10                  // r10 = n - 6
        jl .Lscalar_pass_\@           // if n < 6, skip vector loop
        lea (\src, %r10, 8), %r10     // r10 = end_p = src + (n-6)*8

.Lvector_loop_\@:
        vmovupd (%r11), %ymm0         // left   = src[i-1 .. i+2]
        vmovupd 8(%r11), %ymm1        // center = src[i   .. i+3]
        vmovupd 16(%r11), %ymm2       // right  = src[i+1 .. i+4]
        vaddpd %ymm1, %ymm0, %ymm0    // ymm0 = left + center
        vaddpd %ymm2, %ymm0, %ymm0    // ymm0 = left + center + right
        vmulpd %ymm3, %ymm0, %ymm0    // ymm0 = (left+center+right) * (1/3)
        vmovupd %ymm0, (%rax)         // store to dst[i .. i+3]
        add $32, %r11                 // p += 4*8
        add $32, %rax                 // q += 4*8
        cmp %r10, %r11
        jle .Lvector_loop_\@

.Lscalar_pass_\@:
        mov %rsi, %r10
        sub $2, %r10                  // r10 = n - 2
        lea (\dst, %r10, 8), %r10     // r10 = end_q = dst + (n-2)*8

.Lscalar_loop_\@:
        cmp %r10, %rax                // compare q (rax) with end_q (r10)
        ja .Lpass_done_\@             // exit if q > end_q (unsigned)
        vmovsd (%r11), %xmm0          // src[i-1]
        vmovsd 8(%r11), %xmm1         // src[i]
        vmovsd 16(%r11), %xmm2        // src[i+1]
        vaddsd %xmm1, %xmm0, %xmm0
        vaddsd %xmm2, %xmm0, %xmm0
        vmulsd %xmm3, %xmm0, %xmm0    // multiply by 1/3 (low 64 bits of ymm3)
        vmovsd %xmm0, (%rax)          // store to dst[i]
        add $8, %r11
        add $8, %rax
        jmp .Lscalar_loop_\@

.Lpass_done_\@:
.endm

jacobi1d:
        // Load constant 1.0/3.0 into %ymm3 (broadcast to all 4 lanes)
        movabs $0x3fd5555555555555, %rax
        vmovq %rax, %xmm3
        vbroadcastsd %xmm3, %ymm3

        // Outer loop over tsteps (in %rdi)
        test %rdi, %rdi
        jle .Lend

.Loop_tsteps:
        // Pass 1: compute B from A (src=A, dst=B)
        DO_PASS %rdx, %rcx
        // Pass 2: compute A from B (src=B, dst=A)
        DO_PASS %rcx, %rdx

        dec %rdi
        jnz .Loop_tsteps

.Lend:
        ret

.size jacobi1d, .-jacobi1d
