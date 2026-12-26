#include <sys/reg.h>
#include <asm/unistd.h>

/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * G = (A * B) * (C * D)
 * A: ni x nk, B: nk x nj, E = A*B: ni x nj
 * C: nj x nm, D: nm x nl, F = C*D: nj x nl
 * G: ni x nl
 *
 * Registers (System V AMD64 ABI):
 * RDI = ni, RSI = nj, RDX = nk, RCX = nl, R8 = nm
 * R9  = E
 * Stack (after pushing 6 callee-saved regs): +48 A, +56 B, +64 F, +72 C, +80 D, +88 G
 */

#define ni     rdi
#define nj     rsi
#define nk     rdx
#define nl     rcx
#define nm     r8

#define pE     r9
#define pA     r10
#define pB     r11
#define pF     r12
#define pC     r13
#define pD     r14
#define pG     r15

#define loop_i rdi    // Reused
#define loop_j rsi    // Reused
#define loop_k rdx    // Reused
#define loop_l rcx    // Reused
#define loop_m r8     // Reused

#define addr_a rbx
#define addr_b rbp
#define addr_c r10    // Reused
#define addr_d r11    // Reused
#define addr_e r12    // Reused
#define addr_f r13    // Reused
#define addr_g r14    // Reused

#define tmp1   r15    // Reused

.text
.balign 32
.globl mm3
.type mm3, @function

mm3:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load stack arguments (6 pushes = 48 bytes offset) */
    movq    48(%rsp), %r10   /* pA */
    movq    56(%rsp), %r11   /* pB */
    movq    64(%rsp), %r12   /* pF */
    movq    72(%rsp), %r13   /* pC */
    movq    80(%rsp), %r14   /* pD */
    movq    88(%rsp), %r15   /* pG */

    /* --- Phase 1: E = A * B (ni x nk) * (nk x nj) = ni x nj --- */
    testq   %ni, %ni
    jle     .L_phase1_done
    testq   %nj, %nj
    jle     .L_phase1_done
    testq   %nk, %nk
    jle     .L_phase1_zero

.L_phase1_outer_i:
    /* loop_i = 0..ni-1 */
    pushq   %ni              /* Save ni */
    movq    %ni, %loop_i

    testq   %nj, %nj
    jle     .L_phase1_next_i

    /* Initialize E row to 0 */
    movq    %pE, %addr_e
    imulq   %nj, %loop_i, %tmp1
    leaq    (%addr_e,%tmp1,8), %addr_e
    xorq    %loop_j, %loop_j
.L_phase1_init_j:
    cmpq    %nj, %loop_j
    jge     .L_phase1_init_done
    leaq    4(%loop_j), %tmp1
    cmpq    %nj, %tmp1
    jg      .L_phase1_init_scalar
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%addr_e,%loop_j,8)
    addq    $4, %loop_j
    jmp     .L_phase1_init_j
.L_phase1_init_scalar:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%addr_e,%loop_j,8)
    incq    %loop_j
    jmp     .L_phase1_init_j
.L_phase1_init_done:

    /* Multiply A(row_i) * B */
    xorq    %loop_k, %loop_k
.L_phase1_loop_k:
    /* Load A[i,k] */
    movq    %pA, %addr_a
    imulq   %nk, %loop_i, %tmp1
    addq    %loop_k, %tmp1
    vmovsd  (%addr_a,%tmp1,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Address of B[k,:] */
    movq    %pB, %addr_b
    imulq   %nj, %loop_k, %tmp1
    leaq    (%addr_b,%tmp1,8), %addr_b

    xorq    %loop_j, %loop_j
.L_phase1_loop_j_vec:
    cmpq    %nj, %loop_j
    jge     .L_phase1_loop_j_scalar
    leaq    4(%loop_j), %tmp1
    cmpq    %nj, %tmp1
    jg      .L_phase1_loop_j_scalar

    vmovupd (%addr_b,%loop_j,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    vmovupd %ymm0, (%addr_e,%loop_j,8)
    addq    $4, %loop_j
    jmp     .L_phase1_loop_j_vec

.L_phase1_loop_j_scalar:
    cmpq    %nj, %loop_j
    jge     .L_phase1_next_k
    vmovsd  (%addr_b,%loop_j,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    vmovsd  %xmm0, (%addr_e,%loop_j,8)
    incq    %loop_j
    jmp     .L_phase1_loop_j_scalar

.L_phase1_next_k:
    incq    %loop_k
    cmpq    %nk, %loop_k
    jl      .L_phase1_loop_k

.L_phase1_next_i:
    popq    %ni
    decq    %ni
    jnz     .L_phase1_outer_i
    jmp     .L_phase1_done

.L_phase1_zero:
    /* ni>0, nj>0, nk=0 => E=0 */
    movq    %ni, %tmp1
    imulq   %nj, %tmp1
    movq    %pE, %addr_e
    xorq    %loop_j, %loop_j
.L_phase1_zero_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%addr_e,%loop_j,8)
    incq    %loop_j
    cmpq    %tmp1, %loop_j
    jl      .L_phase1_zero_loop

.L_phase1_done:

    /* --- Phase 2: F = C * D (nj x nm) * (nm x nl) = nj x nl --- */
    testq   %nj, %nj
    jle     .L_phase2_done
    testq   %nl, %nl
    jle     .L_phase2_done
    testq   %nm, %nm
    jle     .L_phase2_zero

.L_phase2_outer_j:
    pushq   %nj
    movq    %nj, %loop_j

    testq   %nl, %nl
    jle     .L_phase2_next_j

    /* Initialize F row to 0 */
    movq    %pF, %addr_f
    imulq   %nl, %loop_j, %tmp1
    leaq    (%addr_f,%tmp1,8), %addr_f
    xorq    %loop_l, %loop_l
.L_phase2_init_l:
    cmpq    %nl, %loop_l
    jge     .L_phase2_init_done
    leaq    4(%loop_l), %tmp1
    cmpq    %nl, %tmp1
    jg      .L_phase2_init_scalar
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%addr_f,%loop_l,8)
    addq    $4, %loop_l
    jmp     .L_phase2_init_l
.L_phase2_init_scalar:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%addr_f,%loop_l,8)
    incq    %loop_l
    jmp     .L_phase2_init_l
.L_phase2_init_done:

    /* Multiply C(row_j) * D */
    xorq    %loop_m, %loop_m
.L_phase2_loop_m:
    /* Load C[j,m] */
    movq    %pC, %addr_c
    imulq   %nm, %loop_j, %tmp1
    addq    %loop_m, %tmp1
    vmovsd  (%addr_c,%tmp1,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Address of D[m,:] */
    movq    %pD, %addr_d
    imulq   %nl, %loop_m, %tmp1
    leaq    (%addr_d,%tmp1,8), %addr_d

    xorq    %loop_l, %loop_l
.L_phase2_loop_l_vec:
    cmpq    %nl, %loop_l
    jge     .L_phase2_loop_l_scalar
    leaq    4(%loop_l), %tmp1
    cmpq    %nl, %tmp1
    jg      .L_phase2_loop_l_scalar

    vmovupd (%addr_d,%loop_l,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    vmovupd %ymm0, (%addr_f,%loop_l,8)
    addq    $4, %loop_l
    jmp     .L_phase2_loop_l_vec

.L_phase2_loop_l_scalar:
    cmpq    %nl, %loop_l
    jge     .L_phase2_next_m
    vmovsd  (%addr_d,%loop_l,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    vmovsd  %xmm0, (%addr_f,%loop_l,8)
    incq    %loop_l
    jmp     .L_phase2_loop_l_scalar

.L_phase2_next_m:
    incq    %loop_m
    cmpq    %nm, %loop_m
    jl      .L_phase2_loop_m

.L_phase2_next_j:
    popq    %nj
    decq    %nj
    jnz     .L_phase2_outer_j
    jmp     .L_phase2_done

.L_phase2_zero:
    movq    %nj, %tmp1
    imulq   %nl, %tmp1
    movq    %pF, %addr_f
    xorq    %loop_l, %loop_l
.L_phase2_zero_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%addr_f,%loop_l,8)
    incq    %loop_l
    cmpq    %tmp1, %loop_l
    jl      .L_phase2_zero_loop

.L_phase2_done:

    /* --- Phase 3: G = E * F (ni x nj) * (nj x nl) = ni x nl --- */
    testq   %ni, %ni
    jle     .L_done
    testq   %nl, %nl
    jle     .L_done
    testq   %nj, %nj
    jle     .L_phase3_zero

.L_phase3_outer_i:
    pushq   %ni
    movq    %ni, %loop_i

    testq   %nl, %nl
    jle     .L_phase3_next_i

    /* Initialize G row to 0 */
    movq    %pG, %addr_g
    imulq   %nl, %loop_i, %tmp1
    leaq    (%addr_g,%tmp1,8), %addr_g
    xorq    %loop_l, %loop_l
.L_phase3_init_l:
    cmpq    %nl, %loop_l
    jge     .L_phase3_init_done
    leaq    4(%loop_l), %tmp1
    cmpq    %nl, %tmp1
    jg      .L_phase3_init_scalar
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%addr_g,%loop_l,8)
    addq    $4, %loop_l
    jmp     .L_phase3_init_l
.L_phase3_init_scalar:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%addr_g,%loop_l,8)
    incq    %loop_l
    jmp     .L_phase3_init_l
.L_phase3_init_done:

    /* Multiply E(row_i) * F */
    xorq    %loop_j, %loop_j
.L_phase3_loop_j:
    /* Load E[i,j] */
    movq    %pE, %addr_e
    imulq   %nj, %loop_i, %tmp1
    addq    %loop_j, %tmp1
    vmovsd  (%addr_e,%tmp1,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Address of F[j,:] */
    movq    %pF, %addr_f
    imulq   %nl, %loop_j, %tmp1
    leaq    (%addr_f,%tmp1,8), %addr_f

    xorq    %loop_l, %loop_l
.L_phase3_loop_l_vec:
    cmpq    %nl, %loop_l
    jge     .L_phase3_loop_l_scalar
    leaq    4(%loop_l), %tmp1
    cmpq    %nl, %tmp1
    jg      .L_phase3_loop_l_scalar

    vmovupd (%addr_f,%loop_l,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    vmovupd %ymm0, (%addr_g,%loop_l,8)
    addq    $4, %loop_l
    jmp     .L_phase3_loop_l_vec

.L_phase3_loop_l_scalar:
    cmpq    %nl, %loop_l
    jge     .L_phase3_next_j
    vmovsd  (%addr_f,%loop_l,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    vmovsd  %xmm0, (%addr_g,%loop_l,8)
    incq    %loop_l
    jmp     .L_phase3_loop_l_scalar

.L_phase3_next_j:
    incq    %loop_j
    cmpq    %nj, %loop_j
    jl      .L_phase3_loop_j

.L_phase3_next_i:
    popq    %ni
    decq    %ni
    jnz     .L_phase3_outer_i
    jmp     .L_done

.L_phase3_zero:
    movq    %ni, %tmp1
    imulq   %nl, %tmp1
    movq    %pG, %addr_g
    xorq    %loop_l, %loop_l
.L_phase3_zero_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%addr_g,%loop_l,8)
    incq    %loop_l
    cmpq    %tmp1, %loop_l
    jl      .L_phase3_zero_loop

.L_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
