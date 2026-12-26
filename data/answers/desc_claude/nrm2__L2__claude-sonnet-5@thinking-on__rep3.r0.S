.globl nrm2
.text
.type nrm2, @function
nrm2:
    vxorpd %ymm0, %ymm0, %ymm0
    mov    %rdi, %rcx          /* rcx = n */
    xor    %rax, %rax          /* rax = scalar start index */

    cmp    $4, %rcx
    jl     .Lscalar_tail

    mov    %rcx, %r8
    shr    $2, %r8              /* r8 = number of 4-wide iterations */
    xor    %r9, %r9             /* r9 = element index processed by vector loop */

.Lvec_loop:
    vmovupd (%rsi, %r9, 8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r9
    dec     %r8
    jnz     .Lvec_loop

    mov     %r9, %rax           /* continue scalar loop from here */

.Lscalar_tail:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0  /* xmm0[0] = sum of the 4 partial sums */

.Lscalar_loop:
    cmp    %rcx, %rax
    jge    .Ldone
    vmovsd (%rsi, %rax, 8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc    %rax
    jmp    .Lscalar_loop

.Ldone:
    sqrtsd %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
