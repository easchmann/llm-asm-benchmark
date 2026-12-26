/* x86-64 AT&T-syntax implementation of:
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * work must hold 3*nx*ny*nz doubles, used as:
 *   r  = work[0 .. n-1]
 *   p  = work[n .. 2n-1]
 *   Ap = work[2n .. 3n-1]
 */

    .section .rodata
    .align 8
.Lsix:
    .double 6.0

    .text

/* ---------------------------------------------------------------
 * ROWSET DST, SRC, CNT : for k in [0,CNT): DST[k] = 6*SRC[k]
 * clobbers: %rcx, %xmm0
 * --------------------------------------------------------------- */
.macro ROWSET DST, SRC, CNT
    xor %rcx, %rcx
.Lrs_loop\@:
    cmp \CNT, %rcx
    jge .Lrs_done\@
    movsd (\SRC,%rcx,8), %xmm0
    mulsd .Lsix(%rip), %xmm0
    movsd %xmm0, (\DST,%rcx,8)
    inc %rcx
    jmp .Lrs_loop\@
.Lrs_done\@:
.endm

/* ---------------------------------------------------------------
 * ROWSUB DST, SRC, CNT : for k in [0,CNT): DST[k] -= SRC[k]
 * clobbers: %rcx, %xmm0, %xmm1
 * --------------------------------------------------------------- */
.macro ROWSUB DST, SRC, CNT
    xor %rcx, %rcx
.Lru_loop\@:
    cmp \CNT, %rcx
    jge .Lru_done\@
    movsd (\DST,%rcx,8), %xmm0
    movsd (\SRC,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (\DST,%rcx,8)
    inc %rcx
    jmp .Lru_loop\@
.Lru_done\@:
.endm

/* ---------------------------------------------------------------
 * MATVEC : out = A * src, where src is read from off_mvsrc(%rsp)
 * and out is written to off_mvdst(%rsp).
 * Uses persistent regs: %r12=nx, %r13=ny, %r14=nz (not modified).
 * Clobbers: %rax,%rcx,%rdx,%rsi,%rdi,%r8,%r9,%r10,%r11
 * --------------------------------------------------------------- */
.macro MATVEC
    xor %r10, %r10               /* i = 0 */
.Lmv_iloop\@:
    cmp %r12, %r10
    jge .Lmv_idone\@
    xor %r11, %r11               /* j = 0 */
.Lmv_jloop\@:
    cmp %r13, %r11
    jge .Lmv_jdone\@

    /* base element index = (i*ny + j)*nz */
    mov %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    imul %r14, %rax

    mov off_mvsrc(%rsp), %rsi
    lea (%rsi,%rax,8), %rsi       /* u_row */
    mov off_mvdst(%rsp), %rdi
    lea (%rdi,%rax,8), %rdi       /* out_row */

    /* Step A: out_row[k] = 6*u_row[k] */
    ROWSET %rdi, %rsi, %r14

    /* Step B: i>0 -> out_row -= row(i-1,j) */
    test %r10, %r10
    jz .Lmv_skipB\@
    mov off_stridei(%rsp), %r9
    shl $3, %r9
    mov %rsi, %r8
    sub %r9, %r8
    ROWSUB %rdi, %r8, %r14
.Lmv_skipB\@:

    /* Step C: i<nx-1 -> out_row -= row(i+1,j) */
    mov %r12, %r9
    dec %r9
    cmp %r9, %r10
    jge .Lmv_skipC\@
    mov off_stridei(%rsp), %r9
    shl $3, %r9
    lea (%rsi,%r9), %r8
    ROWSUB %rdi, %r8, %r14
.Lmv_skipC\@:

    /* Step D: j>0 -> out_row -= row(i,j-1) */
    test %r11, %r11
    jz .Lmv_skipD\@
    mov %r14, %r9
    shl $3, %r9
    mov %rsi, %r8
    sub %r9, %r8
    ROWSUB %rdi, %r8, %r14
.Lmv_skipD\@:

    /* Step E: j<ny-1 -> out_row -= row(i,j+1) */
    mov %r13, %r9
    dec %r9
    cmp %r9, %r11
    jge .Lmv_skipE\@
    mov %r14, %r9
    shl $3, %r9
    lea (%rsi,%r9), %r8
    ROWSUB %rdi, %r8, %r14
.Lmv_skipE\@:

    /* Step F: out_row[k] -= u_row[k-1], k=1..nz-1 */
    /* Step G: out_row[k] -= u_row[k+1], k=0..nz-2 */
    mov %r14, %rdx
    dec %rdx
    lea 8(%rdi), %r8
    ROWSUB %r8, %rsi, %rdx
    lea 8(%rsi), %r8
    ROWSUB %rdi, %r8, %rdx

    inc %r11
    jmp .Lmv_jloop\@
.Lmv_jdone\@:
    inc %r10
    jmp .Lmv_iloop\@
.Lmv_idone\@:
.endm

/* stack frame offsets */
    .equ off_work,    0
    .equ off_n,        8
    .equ off_stridei, 16
    .equ off_rptr,    24
    .equ off_pptr,    32
    .equ off_apptr,   40
    .equ off_rr,      48
    .equ off_mvsrc,   56
    .equ off_mvdst,   64
    .equ off_alpha,   72
    .equ off_pAp,     80
    .equ off_rrnew,   88
    .equ off_beta,    96
    .equ FRAMESZ,     112

    .globl cg
    .type cg,@function
cg:
    mov 8(%rsp), %r10        /* capture 7th arg (work) before touching rsp */

    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $FRAMESZ, %rsp

    mov %rdi, %r12            /* nx */
    mov %rsi, %r13            /* ny */
    mov %rdx, %r14            /* nz */
    mov %rcx, %r15            /* iters */
    mov %r8,  %rbx            /* b */
    mov %r9,  %rbp            /* x */
    mov %r10, off_work(%rsp)  /* work */

    /* n = nx*ny*nz */
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, off_n(%rsp)

    /* stride_i = ny*nz */
    mov %r13, %rax
    imul %r14, %rax
    mov %rax, off_stridei(%rsp)

    /* r_ptr = work ; p_ptr = work + n ; ap_ptr = work + 2n */
    mov off_work(%rsp), %rax
    mov %rax, off_rptr(%rsp)
    mov off_n(%rsp), %rcx
    lea (%rax,%rcx,8), %rdx
    mov %rdx, off_pptr(%rsp)
    lea (%rdx,%rcx,8), %rsi
    mov %rsi, off_apptr(%rsp)

    /* temp = A*x  (store into ap buffer temporarily) */
    mov %rbp, off_mvsrc(%rsp)
    mov off_apptr(%rsp), %rax
    mov %rax, off_mvdst(%rsp)
    MATVEC

    /* r = b - temp */
    mov off_rptr(%rsp), %rdi
    mov off_apptr(%rsp), %rsi
    mov %rbx, %rdx
    mov off_n(%rsp), %rcx
    xor %rax, %rax
.Linit_r:
    cmp %rcx, %rax
    jge .Linit_r_done
    movsd (%rdx,%rax,8), %xmm0
    movsd (%rsi,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    inc %rax
    jmp .Linit_r
.Linit_r_done:

    /* p = r */
    mov off_pptr(%rsp), %rdi
    mov off_rptr(%rsp), %rsi
    mov off_n(%rsp), %rcx
    xor %rax, %rax
.Lcopy_p:
    cmp %rcx, %rax
    jge .Lcopy_p_done
    movsd (%rsi,%rax,8), %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    inc %rax
    jmp .Lcopy_p
.Lcopy_p_done:

    /* rr = dot(r,r) */
    mov off_rptr(%rsp), %rsi
    mov off_n(%rsp), %rcx
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.Ldot_init:
    cmp %rcx, %rax
    jge .Ldot_init_done
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .Ldot_init
.Ldot_init_done:
    movsd %xmm0, off_rr(%rsp)

.Literloop:
    test %r15, %r15
    jle .Literdone
    dec %r15

    /* Ap = A*p */
    mov off_pptr(%rsp), %rax
    mov %rax, off_mvsrc(%rsp)
    mov off_apptr(%rsp), %rax
    mov %rax, off_mvdst(%rsp)
    MATVEC

    /* pAp = dot(p, Ap) */
    mov off_pptr(%rsp), %rsi
    mov off_apptr(%rsp), %rdi
    mov off_n(%rsp), %rcx
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.Ldot_pAp:
    cmp %rcx, %rax
    jge .Ldot_pAp_done
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdi,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .Ldot_pAp
.Ldot_pAp_done:
    movsd %xmm0, off_pAp(%rsp)

    /* alpha = rr / pAp */
    movsd off_rr(%rsp), %xmm0
    movsd off_pAp(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, off_alpha(%rsp)

    /* x += alpha*p ; r -= alpha*Ap */
    mov %rbp, %rdi
    mov off_pptr(%rsp), %rsi
    mov off_rptr(%rsp), %rdx
    mov off_apptr(%rsp), %r8
    mov off_n(%rsp), %rcx
    movsd off_alpha(%rsp), %xmm3
    xor %rax, %rax
.Lupdate:
    cmp %rcx, %rax
    jge .Lupdate_done
    movsd (%rsi,%rax,8), %xmm0
    mulsd %xmm3, %xmm0
    movsd (%rdi,%rax,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rdi,%rax,8)

    movsd (%r8,%rax,8), %xmm0
    mulsd %xmm3, %xmm0
    movsd (%rdx,%rax,8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%rdx,%rax,8)

    inc %rax
    jmp .Lupdate
.Lupdate_done:

    /* rr_new = dot(r,r) */
    mov off_rptr(%rsp), %rsi
    mov off_n(%rsp), %rcx
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.Ldot_rrnew:
    cmp %rcx, %rax
    jge .Ldot_rrnew_done
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .Ldot_rrnew
.Ldot_rrnew_done:
    movsd %xmm0, off_rrnew(%rsp)

    /* beta = rr_new / rr */
    movsd off_rrnew(%rsp), %xmm0
    movsd off_rr(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, off_beta(%rsp)

    /* p = r + beta*p */
    mov off_pptr(%rsp), %rdi
    mov off_rptr(%rsp), %rsi
    mov off_n(%rsp), %rcx
    movsd off_beta(%rsp), %xmm3
    xor %rax, %rax
.Lpupdate:
    cmp %rcx, %rax
    jge .Lpupdate_done
    movsd (%rdi,%rax,8), %xmm0
    mulsd %xmm3, %xmm0
    movsd (%rsi,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    inc %rax
    jmp .Lpupdate
.Lpupdate_done:

    /* rr = rr_new */
    movsd off_rrnew(%rsp), %xmm0
    movsd %xmm0, off_rr(%rsp)

    jmp .Literloop

.Literdone:
    movsd off_rr(%rsp), %xmm0

    add $FRAMESZ, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size cg, .-cg
