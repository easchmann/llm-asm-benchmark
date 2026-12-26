/* spark_weno.S */
.globl spark_weno

.text
spark_weno:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* arguments: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, r8=qm, 16(%rbp)=qp */
    /* Wait - System V: rdi, rsi, rdx, rcx, r8, r9 for first 6 args */
    /* Actually for 7 args: rdi, rsi, rdx, rcx, r8, r9, then stack */
    /* Flat is rdx, smalldens is xmm0 (4th arg), smallpres is xmm1 (5th arg), qm is r8 (6th), qp is on stack */
    
    /* Let me re-check: n=rdi, q=rsi, flat=rdx, smalldens=xmm0 (4th arg), smallpres=xmm1 (5th), qm=r8 (6th), qp=stack[16] */
    movq  %rdi, %r10          /* n */
    movq  %rsi, %r11          /* q */
    movq  %rdx, %r12          /* flat */
    movsd %xmm0, %xmm14       /* smalldens */
    movsd %xmm1, %xmm15       /* smallpres */
    movq  %r8, %r13           /* qm */
    movq  16(%rbp), %r14      /* qp */

    xorl %ebx, %ebx           /* i = 0 */

.Lloop_i:
    cmpq %r10, %rbx
    jge  .Ldone

    /* load flat[i] */
    movsd (%r12,%rbx,8), %xmm13   /* flat_val */

    /* loop over 7 variables */
    xorl %r15d, %r15d

.Lloop_var:
    cmpl $7, %r15d
    jge .Lnext_i

    /* compute base offset: 7*i + var, times 8 for bytes */
    movslq %ebx, %rax
    imulq  $7, %rax
    addq   %r15, %rax
    shlq   $3, %rax          /* byte offset from start of q (for cell i-2) */

    /* Instead of using offset math incorrectly, let me load directly:
       cell i-2 is at q[7*(i-2+2)+var] = q[7*i+var] */
    /* s0: q[7*i+var] */
    movsd (%r11,%rax), %xmm0
    /* s1: q[7*(i+1)+var] = q[7*i+var+56] */
    movsd 56(%r11,%rax), %xmm1
    /* s2: q[7*(i+2)+var] = q[7*i+var+112] */
    movsd 112(%r11,%rax), %xmm2
    /* s3: q[7*(i+3)+var] = q[7*i+var+168] */
    movsd 168(%r11,%rax), %xmm3
    /* s4: q[7*(i+4)+var] = q[7*i+var+224] */
    movsd 224(%r11,%rax), %xmm4

    /* Compute smoothness indicators b1, b2, b3 */
    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd %xmm0, %xmm5
    addsd %xmm2, %xmm5       /* s0+s2 */
    movsd %xmm1, %xmm6
    addsd %xmm1, %xmm6       /* 2*s1 */
    subsd %xmm6, %xmm5       /* s0-2s1+s2 */
    mulsd %xmm5, %xmm5       /* square */
    mulsd .L13_12(%rip), %xmm5

    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7      /* 4*s1 */
    subsd %xmm7, %xmm6      /* s0-4s1 */
    movsd %xmm2, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm2, %xmm7      /* 3*s2 */
    addsd %xmm7, %xmm6      /* s0-4s1+3s2 */
    mulsd %xmm6, %xmm6
    mulsd .L1_4(%rip), %xmm6
    addsd %xmm6, %xmm5      /* b1 */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd %xmm1, %xmm6
    addsd %xmm3, %xmm6      /* s1+s3 */
    movsd %xmm2, %xmm7
    addsd %xmm2, %xmm7      /* 2*s2 */
    subsd %xmm7, %xmm6      /* s1-2s2+s3 */
    mulsd %xmm6, %xmm6
    mulsd .L13_12(%rip), %xmm6

    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7      /* s1-s3 */
    mulsd %xmm7, %xmm7
    mulsd .L1_4(%rip), %xmm7
    addsd %xmm7, %xmm6      /* b2 */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movsd %xmm2, %xmm7
    addsd %xmm4, %xmm7      /* s2+s4 */
    movsd %xmm3, %xmm8
    addsd %xmm3, %xmm8      /* 2*s3 */
    subsd %xmm8, %xmm7      /* s2-2s3+s4 */
    mulsd %xmm7, %xmm7
    mulsd .L13_12(%rip), %xmm7

    movsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8      /* 3*s2 */
    movsd %xmm3, %xmm9
    addsd %xmm3, %xmm9
    addsd %xmm3, %xmm9
    addsd %xmm3, %xmm9      /* 4*s3 */
    subsd %xmm9, %xmm8      /* 3s2-4s3 */
    addsd %xmm4, %xmm8      /* 3s2-4s3+s4 */
    mulsd %xmm8, %xmm8
    mulsd .L1_4(%rip), %xmm8
    addsd %xmm8, %xmm7      /* b3 */

    /* tau = |b1-b3| */
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd .Labs_mask(%rip), %xmm8

    /* c_k = 1 + tau/(bk+1e-36) */
    movsd .L1e_36(%rip), %xmm9
    movsd %xmm5, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11
    addsd .Lone(%rip), %xmm11  /* c1 */

    movsd %xmm6, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm12
    divsd %xmm10, %xmm12
    addsd .Lone(%rip), %xmm12  /* c2 */

    movsd %xmm7, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm9
    divsd %xmm10, %xmm9
    addsd .Lone(%rip), %xmm9   /* c3 */

    /* weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3 */
    movsd .L0_1(%rip), %xmm10
    mulsd %xmm11, %xmm10    /* w1 */
    movsd .L0_6(%rip), %xmm11
    mulsd %xmm12, %xmm11    /* w2 */
    movsd .L0_3(%rip), %xmm12
    mulsd %xmm9, %xmm12     /* w3 */

    /* sum and normalize */
    movsd %xmm10, %xmm9
    addsd %xmm11, %xmm9
    addsd %xmm12, %xmm9     /* sum */

    /* normalized weights in xmm10, xmm11, xmm12 */
    movsd %xmm10, %xmm13
    divsd %xmm9, %xmm13     /* w1_norm */
    movsd %xmm11, %xmm14
    divsd %xmm9, %xmm14     /* w2_norm */
    movsd %xmm12, %xmm15
    divsd %xmm9, %xmm15     /* w3_norm */

    /* Compute right face candidates */
    /* r0 = (2*s0 - 7*s1 + 11*s2)/6 */
    movsd %xmm0, %xmm9
    addsd %xmm0, %xmm9          /* 2*s0 */
    movsd %xmm1, %xmm10
    addsd %xmm1, %xmm10
    addsd %xmm1, %xmm10
    addsd %xmm1, %xmm10
    addsd %xmm1, %xmm10
    addsd %xmm1, %xmm10
    addsd %xmm1, %xmm10        /* 7*s1 */
    subsd %xmm10, %xmm9
    movsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm2, %xmm10        /* 11*s2 */
    addsd %xmm10, %xmm9
    divsd .Lsix(%rip), %xmm9

    /* r1 = (-s1 + 5*s2 + 2*s3)/6 */
    movsd %xmm1, %xmm10
    movsd %xmm2, %xmm11
    addsd %xmm2, %xmm11
    addsd %xmm2, %xmm11
    addsd %xmm2, %xmm11
    addsd %xmm2, %xmm11
    addsd %xmm2, %xmm11        /* 5*s2 */
    subsd %xmm10, %xmm11
    movsd %xmm3, %xmm10
    addsd %xmm3, %xmm10
    addsd %xmm10, %xmm11       /* +2*s3 */
    divsd .Lsix(%rip), %xmm11

    /* r2 = (2*s2 + 5*s3 - s4)/6 */
    movsd %xmm2, %xmm10
    addsd %xmm2, %xmm10        /* 2*s2 */
    movsd %xmm3, %xmm12
    addsd %xmm3, %xmm12
    addsd %xmm3, %xmm12
    addsd %xmm3, %xmm12
    addsd %xmm3, %xmm12
    addsd %xmm3, %xmm12        /* 5*s3 */
    addsd %xmm12, %xmm10
    subsd %xmm4, %xmm10
    divsd .Lsix(%rip), %xmm10

    /* weighted right face */
    mulsd %xmm13, %xmm9
    mulsd %xmm14, %xmm11
    mulsd %xmm15, %xmm10
    addsd %xmm11, %xmm9
    addsd %xmm10, %xmm9        /* right_face_raw */

    /* Compute left face candidates */
    /* l0 = (-s0 + 5*s1 + 2*s2)/6 */
    movsd %xmm0, %xmm10
    movsd %xmm1, %xmm11
    addsd %xmm1, %xmm11
    addsd %xmm1, %xmm11
    addsd %xmm1, %xmm11
    addsd %xmm1, %xmm11
    addsd %xmm1, %xmm11        /* 5*s1 */
    subsd %xmm10, %xmm11
    movsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm10, %xmm11       /* +2*s2 */
    divsd .Lsix(%rip), %xmm11

    /* l1 = (2*s1 + 5*s2 - s3)/6 */
    movsd %xmm1, %xmm10
    addsd %xmm1, %xmm10        /* 2*s1 */
    movsd %xmm2, %xmm12
    addsd %xmm2, %xmm12
    addsd %xmm2, %xmm12
    addsd %xmm2, %xmm12
    addsd %xmm2, %xmm12
    addsd %xmm2, %xmm12        /* 5*s2 */
    addsd %xmm12, %xmm10
    subsd %xmm3, %xmm10
    divsd .Lsix(%rip), %xmm10

    /* l2 = (11*s2 - 7*s3 + 2*s4)/6 */
    movsd %xmm2, %xmm12
    addsd %xmm2, %xmm12
    addsd %xmm2, %xmm12
    addsd %xmm2, %xmm12
    addsd %xmm2, %xmm12
    addsd %xmm2, %xmm12
    addsd %xmm2, %xmm12
    addsd %xmm2, %xmm12
    addsd %xmm2, %xmm12
    addsd %xmm2, %xmm12
    addsd %xmm2, %xmm12        /* 11*s2 */
    movsd %xmm3, %xmm11
    addsd %xmm3, %xmm11
    addsd %xmm3, %xmm11
    addsd %xmm3, %xmm11
    addsd %xmm3, %xmm11
    addsd %xmm3, %xmm11
    addsd %xmm3, %xmm11        /* 7*s3 */
    subsd %xmm11, %xmm12
    movsd %xmm4, %xmm11
    addsd %xmm4, %xmm11
    addsd %xmm11, %xmm12       /* +2*s4 */
    divsd .Lsix(%rip), %xmm12

    /* weighted left face */
    mulsd %xmm13, %xmm11       /* l0 * w1_norm */
    mulsd %xmm14, %xmm10       /* l1 * w2_norm */
    mulsd %xmm15, %xmm12       /* l2 * w3_norm */
    addsd %xmm10, %xmm11
    addsd %xmm12, %xmm11       /* left_face_raw */

    /* Mix with s2: face = flat[i]*face + (1-flat[i])*s2 */
    /* flat_val is in xmm13 */
    movsd %xmm13, %xmm10       /* flat_val */
    movsd %xmm9, %xmm12        /* right_face_raw */
    mulsd %xmm10, %xmm12       /* flat*right */
    movsd .Lone(%rip), %xmm11
    subsd %xmm10, %xmm11       /* 1-flat */
    mulsd %xmm2, %xmm11        /* (1-flat)*s2 */
    addsd %xmm11, %xmm12       /* right_face */

    movsd %xmm13, %xmm10       /* flat_val */
    movsd %xmm11? Actually we need to recompute */
    /* Use a separate register for left */
    movsd %xmm13, %xmm10       /* flat_val */
    movsd %xmm11, %rcx? No - use xmm registers carefully */
    /* Let me redo the mixing cleanly */

    /* Mix right */
    movsd %xmm13, %xmm10       /* flat */
    movsd %xmm9, %xmm12        /* right_raw */
    mulsd %xmm10, %xmm12       /* flat*right_raw */
    movsd .Lone(%rip), %xmm11
    subsd %xmm10, %xmm11       /* 1-flat */
    mulsd %xmm2, %xmm11        /* (1-flat)*s2 */
    addsd %xmm11, %xmm12       /* right_mixed */

    /* Mix left */
    movsd %xmm13, %xmm10       /* flat */
    movsd %xmm11? No - %xmm11 is destroyed */
    /* left_raw is in xmm11, but we destroyed it */
    /* Let me save left_raw before mixing */
    
    /* I need to be more careful with register allocation */
    /* Save left_raw in xmm8 before mixing */
    /* Actually let me just recompute left mixing from the stored value */
    /* But we don't have more registers, so let me use different approach */

    /* Put left_raw back into xmm8 and redo mixing */
    /* Actually the issue is that I destroyed xmm11 */
    /* Let me just recompute the left mixing by saving value */
    
    /* I'll restructure: compute both mixings before destroying anything */

    /* right_raw is in xmm9, left_raw is in xmm11 */
    /* flat is in xmm13 */
    /* Mix right: right = flat*right_raw + (1-flat)*s2 */
    movsd %xmm13, %xmm10       /* flat */
    movsd %xmm9, %xmm12        /* right_raw */
    mulsd %xmm10, %xmm12       /* flat*right_raw */
    movsd .Lone(%rip), %xmm11
    subsd %xmm10, %xmm11       /* 1-flat */
    mulsd %xmm2, %xmm11        /* (1-flat)*s2 */
    addsd %xmm11, %xmm12       /* right_mixed */

    /* left_raw is in xmm11? No, we destroyed xmm11 */
    /* left_raw was in xmm11 before we used it for (1-flat) */
    /* Let me save left_raw in xmm8 before mixing */
    /* But xmm8 was used for tau... */
    
    /* OK, let me backup left_raw in stack or in another approach */
    /* Actually, let me just compute the left mixing before the right mixing */
    
    /* Let me redo this from scratch more carefully */
    
    /* After computing:
       xmm9 = right_raw
       xmm11 = left_raw
       xmm13 = flat_val
       xmm2 = s2  */
    /* Mix left first: left = flat*left_raw + (1-flat)*s2 */
    movsd %xmm13, %xmm10       /* flat */
    movsd %xmm11, %xmm12       /* left_raw */
    mulsd %xmm10, %xmm12       /* flat*left_raw */
    movsd .Lone(%rip), %xmm11
    subsd %xmm10, %xmm11       /* 1-flat */
    mulsd %xmm2, %xmm11        /* (1-flat)*s2 */
    addsd %xmm11, %xmm12       /* left_mixed */
    /* left_mixed in xmm12 */

    /* Mix right: right = flat*right_raw + (1-flat)*s2 */
    movsd %xmm13, %xmm10       /* flat */
    movsd %xmm9, %xmm11        /* right_raw */
    mulsd %xmm10, %xmm11       /* flat*right_raw */
    movsd .Lone(%rip), %xmm9
    subsd %xmm10, %xmm9        /* 1-flat */
    mulsd %xmm2, %xmm9         /* (1-flat)*s2 */
    addsd %xmm9, %xmm11        /* right_mixed */
    /* right_mixed in xmm11, left_mixed in xmm12 */

    /* Check (right - s2)*(s2 - left) <= 0 */
    movsd %xmm11, %xmm10       /* right */
    subsd %xmm2, %xmm10        /* right-s2 */
    movsd %xmm2, %xmm9
    subsd %xmm12, %xmm9        /* s2-left */
    mulsd %xmm9, %xmm10
    xorpd %xmm9, %xmm9
    ucomisd %xmm9, %xmm10
    jbe .Lset_s2

    /* Store results: left_mixed in xmm12, right_mixed in xmm11 */
    movslq %ebx, %rax
    imulq  $7, %rax
    addq   %r15, %rax
    shlq   $3, %rax
    leaq   (%r13,%rax), %rcx
    movsd  %xmm12, (%rcx)
    leaq   (%r14,%rax), %rcx
    movsd  %xmm11, (%rcx)
    jmp .Lvar_done

.Lset_s2:
    movslq %ebx, %rax
    imulq  $7, %rax
    addq   %r15, %rax
    shlq   $3, %rax
    leaq   (%r13,%rax), %rcx
    movsd  %xmm2, (%rcx)
    leaq   (%r14,%rax), %rcx
    movsd  %xmm2, (%rcx)

.Lvar_done:
    incl %r15d
    jmp .Lloop_var

.Lnext_i:
    /* Apply density/pressure clipping */
    movslq %ebx, %rax
    imulq  $7, %rax
    shlq   $3, %rax

    /* density: variable 0 */
    leaq (%r13,%rax), %rcx
    movsd (%rcx), %xmm0
    ucomisd %xmm14, %xmm0
    jae .Ldens_ok_left
    movsd %xmm14, (%rcx)
.Ldens_ok_left:
    leaq (%r14,%rax), %rcx
    movsd (%rcx), %xmm0
    ucomisd %xmm14, %xmm0
    jae .Ldens_ok_right
    movsd %xmm14, (%rcx)
.Ldens_ok_right:

    /* pressure: variable 4 */
    addq $32, %rax
    leaq (%r13,%rax), %rcx
    movsd (%rcx), %xmm0
    ucomisd %xmm15, %xmm0
    jae .Lpres_ok_left
    movsd %xmm15, (%rcx)
.Lpres_ok_left:
    leaq (%r14,%rax), %rcx
    movsd (%rcx), %xmm0
    ucomisd %xmm15, %xmm0
    jae .Lpres_ok_right
    movsd %xmm15, (%rcx)
.Lpres_ok_right:

    incq %rbx
    jmp .Lloop_i

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.L13_12: .double 1.0833333333333333
.L1_4:   .double 0.25
.L1e_36: .double 1e-36
.Lone:   .double 1.0
.L0_1:   .double 0.1
.L0_6:   .double 0.6
.L0_3:   .double 0.3
.Lsix:   .double 6.0
.Labs_mask:
    .quad 0x7fffffffffffffff
