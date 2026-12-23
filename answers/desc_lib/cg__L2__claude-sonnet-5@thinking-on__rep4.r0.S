# x86-64 AT&T syntax, SysV ABI
# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# Grid point (i,j,k) at index (i*ny+j)*nz+k.
# work must hold 3*nx*ny*nz doubles, used as r, p, Ap buffers.

    .text
    .globl cg
    .type cg, @function

cg:
    # read 7th arg (work) from the stack before touching rsp
    movq 8(%rsp), %r11          # r11 = work

    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r12              # nx
    movq %rsi, %r13              # ny
    movq %rdx, %r14              # nz
    movq %r8,  %rbx              # b
    movq %r9,  %rbp              # x

    # n = nx*ny*nz
    movq %r12, %rax
    imulq %r13, %rax
    imulq %r14, %rax
    movq %rax, %r15              # n

    movq %r11, %r8                # r_ptr  = work
    leaq (%r11,%rax,8), %r9        # p_ptr  = work + n
    leaq (%r9,%rax,8), %r10          # Ap_ptr = work + 2n

    sub $16, %rsp
    movq %rcx, (%rsp)              # store iters

    # ---- Ap = A * x0 ----
    movq %rbp, %rcx
    movq %r10, %rdx
    call .Lapply_A

    # ---- r = b - Ap ; p = r ----
    xorq %rax, %rax
.Lvsub1:
    cmpq %r15, %rax
    jge .Lvsub1_done
    movsd (%rbx,%rax,8), %xmm0
    subsd (%r10,%rax,8), %xmm0
    movsd %xmm0, (%r8,%rax,8)
    movsd %xmm0, (%r9,%rax,8)
    incq %rax
    jmp .Lvsub1
.Lvsub1_done:

    # ---- rr = dot(r,r) ----
    xorpd %xmm8, %xmm8
    xorq %rax, %rax
.Ldot1:
    cmpq %r15, %rax
    jge .Ldot1_done
    movsd (%r8,%rax,8), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm8
    incq %rax
    jmp .Ldot1
.Ldot1_done:

.Lmain:
    movq (%rsp), %rax
    testq %rax, %rax
    jle .Lmain_done

    # ---- Ap = A * p ----
    movq %r9, %rcx
    movq %r10, %rdx
    call .Lapply_A

    # ---- pAp = dot(p, Ap) ----
    xorpd %xmm9, %xmm9
    xorq %rax, %rax
.Ldotp:
    cmpq %r15, %rax
    jge .Ldotp_done
    movsd (%r9,%rax,8), %xmm0
    mulsd (%r10,%rax,8), %xmm0
    addsd %xmm0, %xmm9
    incq %rax
    jmp .Ldotp
.Ldotp_done:

    # alpha = rr / pAp
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10

    # ---- x += alpha*p ; r -= alpha*Ap ----
    xorq %rax, %rax
.Lupdate:
    cmpq %r15, %rax
    jge .Lupdate_done
    movsd (%r9,%rax,8), %xmm0
    mulsd %xmm10, %xmm0
    movsd (%rbp,%rax,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rbp,%rax,8)
    movsd (%r10,%rax,8), %xmm2
    mulsd %xmm10, %xmm2
    movsd (%r8,%rax,8), %xmm3
    subsd %xmm2, %xmm3
    movsd %xmm3, (%r8,%rax,8)
    incq %rax
    jmp .Lupdate
.Lupdate_done:

    # ---- rr_new = dot(r,r) ----
    xorpd %xmm9, %xmm9
    xorq %rax, %rax
.Ldotr:
    cmpq %r15, %rax
    jge .Ldotr_done
    movsd (%r8,%rax,8), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm9
    incq %rax
    jmp .Ldotr
.Ldotr_done:

    # beta = rr_new / rr
    movsd %xmm9, %xmm11
    divsd %xmm8, %xmm11

    # ---- p = r + beta*p ----
    xorq %rax, %rax
.Lpupdate:
    cmpq %r15, %rax
    jge .Lpupdate_done
    movsd (%r9,%rax,8), %xmm0
    mulsd %xmm11, %xmm0
    movsd (%r8,%rax,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r9,%rax,8)
    incq %rax
    jmp .Lpupdate
.Lpupdate_done:

    movsd %xmm9, %xmm8           # rr = rr_new

    decq (%rsp)
    jmp .Lmain

.Lmain_done:
    movsd %xmm8, %xmm0
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size cg, .-cg

# -----------------------------------------------------------------
# Internal helper (not exported): dst = A * src, 7-point Laplacian
# with zero Dirichlet boundary.
# In:  rcx = src pointer, rdx = dst pointer
# Uses: r12=nx, r13=ny, r14=nz (read only)
# Clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, xmm0, xmm1, xmm7
# Preserves r8, r9, r10 across the call (saved/restored internally).
# -----------------------------------------------------------------
.Lapply_A:
    push %r8
    push %r9
    push %r10

    movl $6, %eax
    cvtsi2sd %eax, %xmm7          # xmm7 = 6.0

    movq %r13, %r11
    imulq %r14, %r11              # r11 = stride_i = ny*nz

    xorq %r9, %r9                 # i = 0
.LaA_iloop:
    cmpq %r12, %r9
    jge .LaA_idone
    xorq %r10, %r10               # j = 0
.LaA_jloop:
    cmpq %r13, %r10
    jge .LaA_jdone

    # row_offset = i*stride_i + j*nz  (elements)
    movq %r9, %r8
    imulq %r11, %r8
    movq %r10, %rax
    imulq %r14, %rax
    addq %rax, %r8

    leaq (%rcx,%r8,8), %rsi       # src row base (k=0)
    leaq (%rdx,%r8,8), %rdi       # dst row base (k=0)

    # pass1: dst_row = 6 * src_row
    xorq %rax, %rax
.LaA_p1:
    cmpq %r14, %rax
    jge .LaA_p1done
    movsd (%rsi,%rax,8), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp .LaA_p1
.LaA_p1done:

    # pass2: i-1 neighbor
    cmpq $0, %r9
    je .LaA_skip2
    leaq (,%r11,8), %rax
    movq %rsi, %r8
    subq %rax, %r8
    xorq %rax, %rax
.LaA_p2:
    cmpq %r14, %rax
    jge .LaA_p2done
    movsd (%rdi,%rax,8), %xmm0
    movsd (%r8,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp .LaA_p2
.LaA_p2done:
.LaA_skip2:

    # pass3: i+1 neighbor
    movq %r12, %rax
    decq %rax
    cmpq %rax, %r9
    jge .LaA_skip3
    leaq (,%r11,8), %rax
    movq %rsi, %r8
    addq %rax, %r8
    xorq %rax, %rax
.LaA_p3:
    cmpq %r14, %rax
    jge .LaA_p3done
    movsd (%rdi,%rax,8), %xmm0
    movsd (%r8,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp .LaA_p3
.LaA_p3done:
.LaA_skip3:

    # pass4: j-1 neighbor
    cmpq $0, %r10
    je .LaA_skip4
    leaq (,%r14,8), %rax
    movq %rsi, %r8
    subq %rax, %r8
    xorq %rax, %rax
.LaA_p4:
    cmpq %r14, %rax
    jge .LaA_p4done
    movsd (%rdi,%rax,8), %xmm0
    movsd (%r8,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp .LaA_p4
.LaA_p4done:
.LaA_skip4:

    # pass5: j+1 neighbor
    movq %r13, %rax
    decq %rax
    cmpq %rax, %r10
    jge .LaA_skip5
    leaq (,%r14,8), %rax
    movq %rsi, %r8
    addq %rax, %r8
    xorq %rax, %rax
.LaA_p5:
    cmpq %r14, %rax
    jge .LaA_p5done
    movsd (%rdi,%rax,8), %xmm0
    movsd (%r8,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp .LaA_p5
.LaA_p5done:
.LaA_skip5:

    # pass6: k-1 neighbor (same row), k = 1 .. nz-1
    movq $1, %rax
.LaA_p6:
    cmpq %r14, %rax
    jge .LaA_p6done
    movsd (%rdi,%rax,8), %xmm0
    movsd -8(%rsi,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp .LaA_p6
.LaA_p6done:

    # pass7: k+1 neighbor (same row), k = 0 .. nz-2
    xorq %rax, %rax
    movq %r14, %r8
    decq %r8
.LaA_p7:
    cmpq %r8, %rax
    jge .LaA_p7done
    movsd (%rdi,%rax,8), %xmm0
    movsd 8(%rsi,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp .LaA_p7
.LaA_p7done:

    incq %r10
    jmp .LaA_jloop
.LaA_jdone:
    incq %r9
    jmp .LaA_iloop
.LaA_idone:

    pop %r10
    pop %r9
    pop %r8
    ret
