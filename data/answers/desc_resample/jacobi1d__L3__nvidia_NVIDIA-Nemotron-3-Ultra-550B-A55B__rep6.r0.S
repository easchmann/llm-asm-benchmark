.section .rodata
.align 32
one_third:
    .quad 0x3fd5555555555555   // 1.0/3.0 as double

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    // Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov     r8, rdi            // tsteps counter (caller-saved)
    mov     r9, rsi            // n (caller-saved)
    mov     r10, rdx           // A base pointer (caller-saved)
    mov     r11, rcx           // B base pointer (caller-saved)

    // Broadcast 1/3 to all lanes of ymm15
    vbroadcastsd ymm15, [rel one_third]

    // Precompute loop bounds: n-5 (vector limit) and n-2 (scalar limit)
    mov     rsi, r9
    sub     rsi, 5             // rsi = n-5 (vector loop upper bound for i)
    mov     rdi, r9
    sub     rdi, 2             // rdi = n-2 (scalar loop upper bound for i)

    test    r8, r8
    jle     .Lend              // tsteps >= 1 guaranteed, but safe

.Louter:
    // ----- Update B from A -----
    // Vectorized part: process 4 elements per iteration (i = 1, 5, 9, ... while i <= n-5)
    mov     rcx, 1             // rcx = i
    cmp     rcx, rsi
    jg      .Lscalar_B

.Lvec_B:
    lea     rax, [r10 + rcx*8]     // address of A[i]
    vmovupd ymm0, [rax - 8]        // A[i-1 .. i+2]
    vmovupd ymm1, [rax]            // A[i   .. i+3]
    vmovupd ymm2, [rax + 8]        // A[i+1 .. i+4]
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vmulpd  ymm0, ymm0, ymm15
    vmovupd [r11 + rcx*8], ymm0    // store to B[i .. i+3]

    add     rcx, 4
    cmp     rcx, rsi
    jle     .Lvec_B

.Lscalar_B:
    // Scalar part for remaining i (rcx .. n-2)
    cmp     rcx, rdi
    jg      .Ldone_B

.Lscalar_B_loop:
    vmovsd  xmm0, [r10 + rcx*8 - 8]   // A[i-1]
    vmovsd  xmm1, [r10 + rcx*8]       // A[i]
    vmovsd  xmm2, [r10 + rcx*8 + 8]   // A[i+1]
    vaddsd  xmm0, xmm0, xmm1
    vaddsd  xmm0, xmm0, xmm2
    vmulsd  xmm0, xmm0, xmm15         // multiply by 1/3
    vmovsd  [r11 + rcx*8], xmm0       // B[i]
    inc     rcx
    cmp     rcx, rdi
    jle     .Lscalar_B_loop

.Ldone_B:
    // ----- Update A from B -----
    mov     rcx, 1
    cmp     rcx, rsi
    jg      .Lscalar_A

.Lvec_A:
    lea     rax, [r11 + rcx*8]     // address of B[i]
    vmovupd ymm0, [rax - 8]        // B[i-1 .. i+2]
    vmovupd ymm1, [rax]            // B[i   .. i+3]
    vmovupd ymm2, [rax + 8]        // B[i+1 .. i+4]
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vmulpd  ymm0, ymm0, ymm15
    vmovupd [r10 + rcx*8], ymm0    // store to A[i .. i+3]

    add     rcx, 4
    cmp     rcx, rsi
    jle     .Lvec_A

.Lscalar_A:
    cmp     rcx, rdi
    jg      .Ldone_A

.Lscalar_A_loop:
    vmovsd  xmm0, [r11 + rcx*8 - 8]   // B[i-1]
    vmovsd  xmm1, [r11 + rcx*8]       // B[i]
    vmovsd  xmm2, [r11 + rcx*8 + 8]   // B[i+1]
    vaddsd  xmm0, xmm0, xmm1
    vaddsd  xmm0, xmm0, xmm2
    vmulsd  xmm0, xmm0, xmm15
    vmovsd  [r10 + rcx*8], xmm0       // A[i]
    inc     rcx
    cmp     rcx, rdi
    jle     .Lscalar_A_loop

.Ldone_A:
    dec     r8
    jnz     .Louter

.Lend:
    ret
.size jacobi1d, .-jacobi1d
