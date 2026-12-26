.text
.globl nrm2
.type nrm2, @function
nrm2:
    movq    %rdi, %rcx              # Number of elements remaining
    vxorpd  %ymm0, %ymm0, %ymm0     # Four partial sums of squares

.Lvector_loop:
    cmpq    $4, %rcx
    jb      .Lreduce

    vmovupd (%rsi), %ymm1           # Load four doubles
    vmulpd  %ymm1, %ymm1, %ymm1     # Square each element
    vaddpd  %ymm1, %ymm0, %ymm0     # Accumulate partial sums

    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Lvector_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # Add upper and lower 128-bit halves
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # XMM0 now holds the vector-loop sum

.Lscalar_loop:
    testq   %rcx, %rcx
    jz      .Lsquare_root

    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    decq    %rcx
    jmp     .Lscalar_loop

.Lsquare_root:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
.size nrm2, .-nrm2

.section .note.GNU-stack,"",@progbits
