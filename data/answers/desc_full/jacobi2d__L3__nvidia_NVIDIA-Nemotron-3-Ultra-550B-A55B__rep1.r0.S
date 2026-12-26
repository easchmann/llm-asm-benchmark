.section .rodata
.align 32
const_0_2_vec:
    .double 0.2, 0.2, 0.2, 0.2
const_0_2_scalar:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function

.macro jacobi_step
    /* Initialize row pointers for i=1 */
    lea RDX, [R10 + RBX]        /* src_row = src + stride */
    mov RSI, R10                /* src_row_up = src */
    lea RDI, [R10 + RBX]        /* src_row_down = src + stride */
    add RDI, RBX                /* src_row_down = src + 2*stride */
    lea RBP, [R11 + RBX]        /* dst_row = dst + stride */

    mov RAX, 1                  /* i = 1 */
.Lrow_loop\@:
    /* Vectorized column loop */
    mov RCX, 1                  /* j = 1 */
    cmp RCX, R12                /* compare with n-5 */
    jg .Lvec_done\@
.Lvec_loop\@:
    vmovupd YMM0, [RDX + RCX*8]          /* center */
    vmovupd YMM1, [RDX + RCX*8 - 8]      /* left */
    vmovupd YMM2, [RDX + RCX*8 + 8]      /* right */
    vmovupd YMM3, [RSI + RCX*8]          /* up */
    vmovupd YMM4, [RDI + RCX*8]          /* down */

    vaddpd YMM5, YMM0, YMM1
    vaddpd YMM5, YMM5, YMM2
    vaddpd YMM5, YMM5, YMM3
    vaddpd YMM5, YMM5, YMM4

    vmulpd YMM5, YMM5, YMM6              /* multiply by 0.2 */

    vmovupd [RBP + RCX*8], YMM5          /* store */

    add RCX, 4
    cmp RCX, R12
    jle .Lvec_loop\@
.Lvec_done\@:
    /* Scalar column loop for remainder */
.Lscalar_loop\@:
    cmp RCX, R13                /* compare with n-2 */
    jg .Lrow_done\@

    movsd XMM0, [RDX + RCX*8]          /* center */
    movsd XMM1, [RDX + RCX*8 - 8]      /* left */
    addsd XMM0, XMM1
    movsd XMM1, [RDX + RCX*8 + 8]      /* right */
    addsd XMM0, XMM1
    movsd XMM1, [RSI + RCX*8]          /* up */
    addsd XMM0, XMM1
    movsd XMM1, [RDI + RCX*8]          /* down */
    addsd XMM0, XMM1
    mulsd XMM0, XMM7                   /* multiply by 0.2 */
    movsd [RBP + RCX*8], XMM0          /* store */

    inc RCX
    jmp .Lscalar_loop\@
.Lrow_done\@:
    /* Advance to next row */
    add RDX, RBX
    add RSI, RBX
    add RDI, RBX
    add RBP, RBX
    inc RAX
    cmp RAX, R13
    jle .Lrow_loop\@
.endm

jacobi2d:
    /* Save callee-saved registers */
    push RBX
    push RBP
    push R12
    push R13

    /* Load arguments */
    mov R8, RDI    /* tsteps */
    mov R9, RSI    /* n */
    mov R10, RDX   /* A */
    mov R11, RCX   /* B */

    /* Compute stride = n * 8 */
    lea RBX, [R9*8]

    /* Compute loop limits */
    lea R12, [R9 - 5]    /* n_minus_5 */
    lea R13, [R9 - 2]    /* row_limit = n-2 */

    /* Load constants */
    vbroadcastsd YMM6, const_0_2_vec(%rip)
    vmovsd XMM7, const_0_2_scalar(%rip)

    /* Check tsteps */
    test R8, R8
    jz .Lend

.Ltsteps_loop:
    /* Step 1: A -> B */
    jacobi_step

    /* Swap src and dst for step 2 */
    xchg R10, R11

    /* Step 2: B -> A */
    jacobi_step

    /* Swap back */
    xchg R10, R11

    dec R8
    jnz .Ltsteps_loop

.Lend:
    /* Restore callee-saved registers */
    pop R13
    pop R12
    pop RBP
    pop RBX
    ret

.size jacobi2d, .-jacobi2d
