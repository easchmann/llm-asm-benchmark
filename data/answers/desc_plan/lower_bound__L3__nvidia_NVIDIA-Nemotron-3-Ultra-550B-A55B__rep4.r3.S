.section .rodata
.align 8
ONE: .quad 1
SIGN_BIT: .quad 0x8000000000000000

.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rdi, %rbx          /* n */
    movq    %rsi, %r12          /* sorted */
    movq    %rdx, %r15          /* q */
    movq    %rcx, %r13          /* keys */
    movq    %r8,  %r14          /* idx */

    /* Compute q4 = q / 4, rem = q % 4 */
    movq    %r15, %rax
    xorq    %rdx, %rdx
    movq    $4, %rcx
    divq    %rcx                /* rax = q4, rdx = rem */
    movq    %rax, %r10          /* q4 counter */
    movq    %rdx, %rcx          /* rem counter */

    /* Broadcast constants */
    vpbroadcastq  %rbx, %ymm15  /* n in all lanes */
    vpbroadcastq  ONE(%rip), %ymm10   /* constant 1 in all lanes */
    vpbroadcastq  SIGN_BIT(%rip), %ymm9  /* sign bit (0x8000...) in all lanes */

    /* Vector loop over chunks of 4 keys */
    testq   %r10, %r10
    jz      .Lvec_done

.Lvec_loop:
    /* Load 4 keys */
    vmovdqu (%r13), %ymm0

    /* Initialize low = 0, high = n */
    vpxor   %ymm2, %ymm2, %ymm2
    vmovdqa %ymm15, %ymm3

    /* Inner binary search loop */
.Linner:
    /* active = (high > low) */
    vpcmpgtq %ymm3, %ymm2, %ymm7
    vmovmskpd %ymm7, %eax
    testl   %eax, %eax
    jz      .Linner_done

    /* mid = (low + high) >> 1 */
    vpaddq  %ymm2, %ymm3, %ymm4
    vpsrlq  $1, %ymm4, %ymm4

    /* Force mid = 0 for inactive lanes to avoid OOB gather */
    vpand   %ymm4, %ymm7, %ymm11

    /* Set sign bit for gather (required by AVX2 VPGATHERQQ) */
    vpor    %ymm11, %ymm9, %ymm11

    /* Gather sorted[mid] */
    vpgatherqq (%r12,%ymm11,8), %ymm1, %ymm11

    /* condition = (sorted[mid] >= key) & active */
    vpcmpgtq %ymm1, %ymm0, %ymm6          /* sorted > key */
    vpcmpeqq %ymm1, %ymm0, %ymm12         /* sorted == key */
    vpor    %ymm12, %ymm6, %ymm6          /* sorted >= key */
    vpand   %ymm6, %ymm7, %ymm6           /* mask with active */

    /* high = blend(high, mid, condition) */
    vpandn  %ymm6, %ymm3, %ymm12          /* high & ~cond */
    vpand   %ymm6, %ymm4, %ymm13          /* mid & cond */
    vpor    %ymm12, %ymm13, %ymm3         /* new high */

    /* low = blend(low, mid+1, active & ~condition) */
    vpaddq  %ymm4, %ymm10, %ymm5          /* mid+1 */
    vpandn  %ymm6, %ymm7, %ymm8           /* active & ~cond */
    vpandn  %ymm8, %ymm2, %ymm12          /* low & ~mask */
    vpand   %ymm8, %ymm5, %ymm13          /* (mid+1) & mask */
    vpor    %ymm12, %ymm13, %ymm2         /* new low */

    jmp     .Linner

.Linner_done:
    /* Store 4 results */
    vmovdqu %ymm2, (%r14)

    /* Advance pointers */
    addq    $32, %r13
    addq    $32, %r14
    decq    %r10
    jnz     .Lvec_loop

.Lvec_done:
    /* Scalar tail for remaining 1-3 keys */
    testq   %rcx, %rcx
    jz      .Lend

.Lscalar_loop:
    movq    (%r13), %r8           /* key */
    movq    $0, %r9               /* low */
    movq    %rbx, %r10            /* high = n */

.Lscalar_inner:
    cmpq    %r9, %r10
    jge     .Lscalar_done
    movq    %r9, %r11
    addq    %r10, %r11
    shrq    $1, %r11              /* mid */
    movq    (%r12,%r11,8), %rax   /* sorted[mid] */
    cmpq    %r8, %rax
    jl      .Lscalar_low_update
    /* sorted[mid] >= key */
    movq    %r11, %r10            /* high = mid */
    jmp     .Lscalar_inner

.Lscalar_low_update:
    leaq    1(%r11), %r9          /* low = mid+1 */
    jmp     .Lscalar_inner

.Lscalar_done:
    movq    %r9, (%r14)           /* store result */
    addq    $8, %r13
    addq    $8, %r14
    decq    %rcx
    jnz     .Lscalar_loop

.Lend:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
