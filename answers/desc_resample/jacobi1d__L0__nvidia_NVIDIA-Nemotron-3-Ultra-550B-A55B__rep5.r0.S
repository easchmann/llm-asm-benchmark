.section .rodata
.align 32
one_third:
    .double 0.33333333333333333333   // 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function

// Macro for one Jacobi pass: src in r8, dst in r9, n in rsi.
// Clobbers: rax, r10, r11, ymm0-ymm3.
.macro DO_PASS
    // vec_limit = (n - 2) rounded down to multiple of 4
    mov     r11, rsi
    sub     r11, 2
    and     r11, -4

    xor     r10, r10                 // element index (in doubles) for vector loop
    test    r11, r11
    jz      \@scalar_start

\@vector_loop:
    // Load three vectors: src[i-1], src[i], src[i+1] for 4 consecutive i
    vmovupd ymm0, [r8 + r10*8]           // src[r10 .. r10+3]
    vmovupd ymm1, [r8 + r10*8 + 8]       // src[r10+1 .. r10+4]
    vmovupd ymm2, [r8 + r10*8 + 16]      // src[r10+2 .. r10+5]

    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vmulpd  ymm0, ymm0, ymm4             // multiply by 1/3

    // Store to dst[i] for i = r10+1 .. r10+4
    vmovupd [r9 + (r10+1)*8], ymm0

    add     r10, 4
    cmp     r10, r11
    jl      \@vector_loop

\@scalar_start:
    // Handle remainder elements (if any) with scalar code
    lea     rax, [r10 + 1]               // first scalar index i
    mov     r11, rsi
    sub     r11, 2                       // r11 = n-2 (last index to update)
    cmp     rax, r11
    jg      \@pass_done

\@scalar_loop:
    vmovsd  xmm0, [r8 + (rax-1)*8]
    vmovsd  xmm1, [r8 + rax*8]
    vmovsd  xmm2, [r8 + (rax+1)*8]
    vaddsd  xmm0, xmm0, xmm1
    vaddsd  xmm0, xmm0, xmm2
    vmulsd  xmm0, xmm0, xmm4             // xmm4 low 64 bits = 1/3
    vmovsd  [r9 + rax*8], xmm0

    inc     rax
    cmp     rax, r11
    jle     \@scalar_loop

\@pass_done:
.endm


jacobi1d:
    // Load constant 1/3 into ymm4 (broadcast to all lanes)
    vbroadcastsd ymm4, [rel one_third]

    // rdi = tsteps, rsi = n, rdx = A, rcx = B
    test    rdi, rdi
    jz      .Lend

.Louter_loop:
    // First pass: src = A (rdx), dst = B (rcx)
    mov     r8, rdx
    mov     r9, rcx
    DO_PASS

    // Second pass: src = B, dst = A (swap pointers)
    xchg    r8, r9
    DO_PASS

    dec     rdi
    jnz     .Louter_loop

.Lend:
    ret

.size jacobi1d, .-jacobi1d
