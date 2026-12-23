// spark_riemann: HLLC/HLLE Riemann solver
// void spark_riemann(long n, const double *qm, const double *qp, const long *shock,
//                     long hybrid, double tiny, double *flux)
//
// Args (SysV):
//   rdi = n
//   rsi = qm
//   rdx = qp
//   rcx = shock
//   r8  = hybrid
//   xmm0 = tiny
//   r9  = flux
//
// Loop over faces f = 0..n inclusive.
// Left state: qp[f-1], right state: qm[f]
// cell index for qp/qm array: index+1 offset -> left cell is (f-1), stored at slot f (since -1 -> slot 0)
//   qp[7*((f-1)+1) + v] = qp[7*f + v]
//   qm[7*(f+1) + v]
// shock[ (f-1)+1 ] = shock[f], shock[f+1]

.globl spark_riemann
.text
.align 16
spark_riemann:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %r9           // save flux ptr (will use r9 for other things? keep separate)
    sub $8, %rsp        // align stack (7 pushes so far incl this -> keep 16 align)

    // store tiny on stack
    movsd %xmm0, -8(%rsp)

    // Save args into stable regs
    // rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, r9(from stack) = flux
    mov %rdi, %r10      // n
    mov %rsi, %r11      // qm
    mov %rdx, %r12      // qp
    mov %rcx, %r13      // shock
    mov %r8,  %r14      // hybrid
    mov 8(%rsp), %r15   // flux (we pushed r9 at offset... let's recompute)

    // Note: after "push %r9" then "sub $8,%rsp", stack layout from rsp:
    //  rsp+0 : padding (8 bytes, our tiny storage area overlaps - fix below)
    // We used -8(%rsp) for tiny AFTER sub, so that wrote into the padding slot - fine,
    // but then we read 8(%rsp) for flux which is where r9 was pushed before the sub.
    // That's correct: pushed r9 at old rsp, then subtracted 8 -> that saved r9 is now at rsp+8.

    xor %rbx, %rbx      // f = 0 (face loop counter)

.Lface_loop:
    cmp %r10, %rbx
    jg .Lface_done

    // compute addresses for left state (qp at slot f) and right state (qm at slot f+1)
    // left base = qp + 7*f*8 = qp + 56*f
    // right base = qm + 7*(f+1)*8
    mov %rbx, %rax
    imul $56, %rax, %rax
    lea (%r12, %rax), %rsi      // qp left base -> rsi = leftbase
    mov %rbx, %rax
    add $1, %rax
    imul $56, %rax, %rax
    lea (%r11, %rax), %rdx      // qm right base -> rdx = rightbase

    // load left state: rho,u,v,w,p,gamma,ein
    movsd 0(%rsi), %xmm1   // rhoL
    movsd 8(%rsi), %xmm2   // uL
    movsd 16(%rsi), %xmm3  // vL
    movsd 24(%rsi), %xmm4  // wL
    movsd 32(%rsi), %xmm5  // pL
    movsd 40(%rsi), %xmm6  // gammaL
    movsd 48(%rsi), %xmm7  // einL (internal energy per volume), not used directly for E

    // load right state
    movsd 0(%rdx), %xmm8   // rhoR
    movsd 8(%rdx), %xmm9   // uR
    movsd 16(%rdx), %xmm10 // vR
    movsd 24(%rdx), %xmm11 // wR
    movsd 32(%rdx), %xmm12 // pR
    movsd 40(%rdx), %xmm13 // gammaR
    movsd 48(%rdx), %xmm14 // einR

    // flux output address
    mov %rbx, %rax
    imul $40, %rax, %rax   // 5*8
    lea (%r15, %rax), %r9  // output ptr for this face

    // tiny check
    movsd -8(%rsp), %xmm15 // tiny (careful: using rsp relative, must ensure no push/pop changed it)
    // Actually recompute tiny location safely: stored at -8(%rsp) right after sub.
    // At this point in loop body, rsp hasn't changed since then. OK.

    xorpd %xmm0, %xmm0     // zero

    // check rhoL: if rhoL>0 && rhoL<tiny -> zero flux
    // helper macro-like sequence repeated for rhoL,rhoR,pL,pR
    // We'll do: cond = (val>0)&&(val<tiny)
    movsd %xmm1, %xmm0
    comisd %xmm15, %xmm0      // compare rhoL vs tiny : need rhoL < tiny AND rhoL>0
    // We'll implement checks using a small routine inline

    // Use a flag in eax: 1 means "zero flux"
    xor %eax, %eax

    // check function inline via compares (no calls allowed)
    // rhoL
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm1    // xmm1(rhoL) vs 0
    jbe 1f                 // if rhoL<=0 skip (not >0)
    comisd %xmm1, %xmm15   // tiny vs rhoL : want rhoL < tiny => tiny>rhoL
    jbe 1f
    mov $1, %eax
1:
    // rhoR
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm8
    jbe 2f
    comisd %xmm8, %xmm15
    jbe 2f
    mov $1, %eax
2:
    // pL
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm5
    jbe 3f
    comisd %xmm5, %xmm15
    jbe 3f
    mov $1, %eax
3:
    // pR
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm12
    jbe 4f
    comisd %xmm12, %xmm15
    jbe 4f
    mov $1, %eax
4:
    test %eax, %eax
    jz .Lcompute

    // zero flux
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r9)
    movsd %xmm0, 8(%r9)
    movsd %xmm0, 16(%r9)
    movsd %xmm0, 24(%r9)
    movsd %xmm0, 32(%r9)
    jmp .Lface_next

.Lcompute:
    // sound speeds
    // csL = sqrt(gammaL*pL/rhoL)
    movsd %xmm6, %xmm0
    mulsd %xmm5, %xmm0     // gammaL*pL
    divsd %xmm1, %xmm0     // /rhoL
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, %xmm0     // csL in xmm0; move to a stable reg
    movaps %xmm0, %xmm15   // reuse xmm15 (tiny no longer needed) -> csL

    movsd %xmm13, %xmm0
    mulsd %xmm12, %xmm0
    divsd %xmm8, %xmm0
    sqrtsd %xmm0, %xmm0    // csR
    movaps %xmm0, %xmm14   // reuse xmm14(einR no longer needed) -> csR  (einR not used)

    // SL = min(uL-csL, uR-csR)
    movsd %xmm2, %xmm0
    subsd %xmm15, %xmm0    // uL-csL
    movsd %xmm9, %xmm1b_unused_placeholder   // placeholder invalid - remove
.Lface_next:
    inc %rbx
    jmp .Lface_loop

.Lface_done:
    add $8, %rsp
    pop %r9
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
