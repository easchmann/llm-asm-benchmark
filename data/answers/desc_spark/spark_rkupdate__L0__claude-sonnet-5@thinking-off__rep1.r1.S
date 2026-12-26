.intel_syntax noprefix
.globl spark_rkupdate
.text
.p2align 4

/*
void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
                     double dt, double dx, double c1, double c2, double c3,
                     double smalldens, double smalle)

Integer args: rdi=n, rsi=s0, rdx=s, rcx=flux
FP args (xmm): xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle
*/

spark_rkupdate:
    test rdi, rdi
    jle .Ldone

    push r12
    push r13
    push r14
    push rbx

    /* r = dt / dx */
    divsd xmm0, xmm1

    /* Stack layout:
       [rsp+0]  = r
       [rsp+8]  = c1
       [rsp+16] = c2
       [rsp+24] = c3
       [rsp+32] = smalldens
       [rsp+40] = smalle
       [rsp+48] = 0.5 constant
       [rsp+56..56+40) = u[0..4] temp (5 doubles, 40 bytes)
       total used: 96 bytes
    */
    sub rsp, 96
    movsd [rsp+0], xmm0
    movsd [rsp+8], xmm2
    movsd [rsp+16], xmm3
    movsd [rsp+24], xmm4
    movsd [rsp+32], xmm5
    movsd [rsp+40], xmm6
    mov rax, 0x3FE0000000000000   /* 0.5 as double bits */
    mov [rsp+48], rax

    xor r10, r10            /* i = 0 */

.Lloop:
    /* a = s0 + 6*i, b = s + 6*i */
    mov rax, r10
    imul rax, rax, 6
    lea r8, [rsi + rax*8]    /* r8 = a */
    lea r9, [rdx + rax*8]    /* r9 = b */

    /* fl = flux + 5*i, fr = fl + 5 */
    mov rax, r10
    imul rax, rax, 5
    lea r11, [rcx + rax*8]   /* r11 = fl */
    lea r14, [r11 + 40]      /* r14 = fr */

    movsd xmm9, [r8]         /* a_dens */
    movsd xmm10, [r9]        /* b_dens */

    xor ebx, ebx
.Lfield:
    cmp ebx, 5
    jge .Lfields_done

    xor eax, eax
    mov eax, ebx
    cmp ebx, 0
    je .Lv0

    lea r12, [r8 + rax*8]      /* &a[v] */
    lea r13, [r9 + rax*8]      /* &b[v] */
    movsd xmm4, [r12]
    mulsd xmm4, xmm9            /* u0_v = a_dens * a[v] */
    movsd xmm5, [r13]
    mulsd xmm5, xmm10           /* us_v = b_dens * b[v] */
    jmp .Lcommon

.Lv0:
    movsd xmm4, xmm9             /* u0_0 = a_dens */
    movsd xmm5, xmm10            /* us_0 = b_dens */

.Lcommon:
    mov eax, ebx
    lea rax, [rax*8]
    movsd xmm6, [r14 + rax]      /* fr[v] */
    subsd xmm6, [r11 + rax]      /* fr[v]-fl[v] */
    mulsd xmm6, [rsp+0]          /* r*(fr-fl) */
    xorpd xmm7, xmm7
    subsd xmm7, xmm6             /* -(r*(fr-fl)) */

    mulsd xmm4, [rsp+8]          /* c1*u0_v */
    mulsd xmm5, [rsp+16]         /* c2*us_v */
    mulsd xmm7, [rsp+24]         /* c3*... */
    addsd xmm4, xmm5
    addsd xmm4, xmm7
    mov eax, ebx
    lea rax, [rax*8]
    movsd [rsp+56 + rax], xmm4

    inc ebx
    jmp .Lfield
.Lfields_done:

    /* Now compute outputs */
    movsd xmm0, [rsp+56+0]     /* u[0] = raw rho */
    movsd xmm1, [rsp+32]       /* smalldens */
    movsd xmm8, xmm0
    maxsd xmm8, xmm1            /* rho = max(u0, smalldens); equals ternary for finite values */

    movsd xmm2, [rsp+56+8]     /* u[1] */
    divsd xmm2, xmm8            /* vx */
    movsd xmm3, [rsp+56+16]    /* u[2] */
    divsd xmm3, xmm8            /* vy */
    movsd xmm4, [rsp+56+24]    /* u[3] */
    divsd xmm4, xmm8            /* vz */
    movsd xmm5, [rsp+56+32]    /* u[4] */
    divsd xmm5, xmm8            /* e (raw) */

    movsd xmm6, [rsp+40]        /* smalle */
    movsd xmm7, xmm5
    minsd xmm7, xmm6             /* e = min(e, smalle) matches "smalle > e ? smalle : e" */
    movsd xmm5, xmm7             /* e final */

    /* ei = e - 0.5*(vx*vx+vy*vy+vz*vz) */
    movsd xmm9, xmm2
    mulsd xmm9, xmm2
    movsd xmm10, xmm3
    mulsd xmm10, xmm3
    addsd xmm9, xmm10
    movsd xmm10, xmm4
    mulsd xmm10, xmm4
    addsd xmm9, xmm10
    mulsd xmm9, [rsp+48]          /* * 0.5 */
    movsd xmm10, xmm5
    subsd xmm10, xmm9             /* ei */

    movsd xmm11, xmm10
    minsd xmm11, xmm6             /* eint = min(ei, smalle) */

    /* store results */
    movsd [r9+0], xmm8           /* DENS = rho */
    movsd [r9+8], xmm2           /* VELX */
    movsd [r9+16], xmm3          /* VELY */
    movsd [r9+24], xmm4          /* VELZ */
    movsd [r9+32], xmm5          /* ENER */
    movsd [r9+40], xmm11         /* EINT */

    inc r10
    cmp r10, rdi
    jl .Lloop

    add rsp, 96
    pop rbx
    pop r14
    pop r13
    pop r12
.Ldone:
    ret
