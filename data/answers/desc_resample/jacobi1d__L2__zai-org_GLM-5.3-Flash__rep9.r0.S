# jacobi1d -- 3-point Jacobi stencil, two half-steps per timestep:
#   B_i = (A_{i-1} + A_i + A_{i+1}) / 3   for 1 <= i <= n-2
#   A_i = (B_{i-1} + B_i + B_{i+1}) / 3   for 1 <= i <= n-2
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX (256-bit FPDIV + unaligned moves); no AVX-512, no calls.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # r12 = tsteps, r13 = m = n-2 (interior count), r14 = A, r15 = B
    mov     %rdi, %r12
    lea     -2(%rsi), %r13
    mov     %rdx, %r14
    mov     %rcx, %r15

    # r10 = (m & ~3) * 8 = full_vectors * 32 : byte limit for vector loop
    mov     %r13, %r10
    and     $-4, %r10
    shl     $3, %r10

    # ymm3 = broadcast(1/3)
    vmovsd  .LCthird(%rip), %xmm1
    vmovddup %xmm1, %ymm3

.Louter:
    # One timestep = two passes over the interior.
    mov     $2, %eax
    mov     %r14, %rdi              # source = A
    mov     %r15, %rsi              # dest   = B
.Lpass:
    xor     %ecx, %ecx              # rcx = byte offset of vector in source
.Lvec:
    cmp     %r10, %rcx
    jae     .Ltail
    # Vector covers source[4j .. 4j+3] as (s[g-1], s[g], s[g+1]) triples;
    # add order ((s[g-1]+s[g])+s[g+1]) matches the scalar expression.
    vmovupd (%rdi,%rcx), %ymm0
    vmovupd 8(%rdi,%rcx), %ymm1
    vmovupd 16(%rdi,%rcx), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rsi,%rcx)
    add     $32, %rcx
    jmp     .Lvec
.Ltail:
    # Scalar remainder: up to 3 interior elements.
    mov     %r13, %r11
    and     $3, %r11
    jz      .Lpnext
    mov     %r10, %rdx              # rdx = byte offset of s[g-1]
.Lscal:
    vmovsd  (%rdi,%rdx), %xmm0
    vmovsd  8(%rdi,%rdx), %xmm1
    vmovsd  16(%rdi,%rdx), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rsi,%rdx)
    add     $8, %rdx
    dec     %r11
    jnz     .Lscal
.Lpnext:
    dec     %eax
    jz      .Ltdone
    xchg    %rdi, %rsi              # second pass: read what we just wrote
    jmp     .Lpass
.Ltdone:
    xchg    %r14, %r15              # array roles swap for next timestep
    dec     %r12
    jnz     .Louter

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  16
.LCthird:
    .quad   0x3FD5555555555555      # double 1.0 / 3.0
