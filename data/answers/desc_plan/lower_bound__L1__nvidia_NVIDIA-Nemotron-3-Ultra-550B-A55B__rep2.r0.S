/* lower_bound.S - AVX2 implementation of lower_bound for long arrays */
/* Calling convention: System V AMD64 ABI */
/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx) */
/* RDI=n, RSI=sorted, RDX=q, RCX=keys, R8=idx */

#include <linux/version.h>

#if defined(__linux__)
.section .text
#else
.section __TEXT,__text,regular,pure_instructions
#endif

.globl lower_bound
.type lower_bound, @function
.align 16

lower_bound:
    /* Prologue: save callee-saved registers and align stack */
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp            /* 6*8+8 = 56 bytes, keeps 16-byte alignment */

    /* Move arguments to callee-saved registers */
    mov     %rdi, %rbx          /* n */
    mov     %rsi, %r12          /* sorted */
    mov     %rdx, %r15          /* q */
    mov     %rcx, %r13          /* keys */
    mov     %r8,  %r14          /* idx */

    /* Prepare vector constants */
    vpcmpeqq %ymm6, %ymm6, %ymm6        /* ymm6 = all ones (0xFFFF...) */
    vmovd    $1, %xmm7
    vpbroadcastq %xmm7, %ymm7           /* ymm7 = broadcast 1 */
    vmovq    %rbx, %xmm8
    vpbroadcastq %xmm8, %ymm8           /* ymm8 = broadcast n */

    /* Process queries in chunks of 4 (AVX2) */
    mov     %r15, %rax                  /* q */
    shr     $2, %rax                    /* q / 4 */
    test    %rax, %rax
    jz      .Lscalar_remainder

.Lvector_loop:
    /* Load 4 keys */
    vmovdqu (%r13), %ymm0               /* ymm0 = keys[0..3] */

    /* Initialize low = 0, high = n */
    vxorpd  %ymm1, %ymm1, %ymm1         /* ymm1 = low = 0 */
    vmovdqa %ymm8, %ymm2                /* ymm2 = high = n */

    /* Binary search loop */
.Lbsearch_loop:
    /* mid = (low + high) >> 1 */
    vpaddq  %ymm1, %ymm2, %ymm3         /* ymm3 = low + high */
    vpsrlq  $1, %ymm3, %ymm3            /* ymm3 = mid */

    /* Gather sorted[mid] using 64-bit indices (vpgatherqq) */
    vpgatherqq (%r12, %ymm3, 8), %ymm4  /* ymm4 = sorted[mid] */

    /* mask = (gathered >= keys) */
    vpcmpgtq %ymm4, %ymm0, %ymm5        /* ymm5 = (keys > gathered) */
    vpxor    %ymm6, %ymm5, %ymm5        /* ymm5 = (gathered >= keys) */

    /* high = blend(high, mid, mask) */
    vpblendvpd %ymm5, %ymm3, %ymm2, %ymm2

    /* low = blend(low, mid+1, ~mask) */
    vpxor    %ymm6, %ymm5, %ymm5        /* ymm5 = ~mask = (gathered < keys) */
    vpaddq   %ymm7, %ymm3, %ymm4        /* ymm4 = mid + 1 */
    vpblendvpd %ymm5, %ymm4, %ymm1, %ymm1

    /* Check if any lane still has low < high */
    vpcmpgtq %ymm1, %ymm2, %ymm5        /* ymm5 = (high > low) */
    vptest   %ymm5, %ymm5
    jnz      .Lbsearch_loop

    /* Store results */
    vmovdqu %ymm1, (%r14)

    /* Advance pointers */
    add     $32, %r13                   /* keys += 4*8 */
    add     $32, %r14                   /* idx  += 4*8 */
    dec     %rax
    jnz     .Lvector_loop

/* Handle remaining 1-3 queries with scalar binary search */
.Lscalar_remainder:
    mov     %r15, %rcx                  /* q */
    and     $3, %rcx                    /* q % 4 */
    test    %rcx, %rcx
    jz      .Ldone

.Lscalar_loop:
    mov     (%r13), %r9                 /* key */
    xor     %rax, %rax                  /* low = 0 */
    mov     %rbx, %r10                  /* high = n */

.Lscalar_bsearch:
    cmp     %rax, %r10
    jge     .Lscalar_done
    mov     %rax, %rdx
    add     %r10, %rdx
    shr     %rdx                        /* mid = (low + high) / 2 */
    mov     (%r12, %rdx, 8), %r11       /* val = sorted[mid] */
    cmp     %r11, %r9
    cmovge  %rdx, %r10                  /* if (val >= key) high = mid */
    lea     1(%rdx), %rdx
    cmovl   %rdx, %rax                  /* else low = mid + 1 */
    jmp     .Lscalar_bsearch

.Lscalar_done:
    mov     %rax, (%r14)                /* idx[i] = low */
    add     $8, %r13
    add     $8, %r14
    dec     %rcx
    jnz     .Lscalar_loop

.Ldone:
    /* Epilogue */
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size lower_bound, .-lower_bound
