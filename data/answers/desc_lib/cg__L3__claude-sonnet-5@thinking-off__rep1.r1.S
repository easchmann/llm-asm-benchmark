.text
.globl cg
.type cg,@function

# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# SysV AMD64: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [stack]=work
cg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $56, %rsp
    # rsp+0 = rr_old  rsp+8 = rr_new  rsp+16 = pAp  rsp+24 = alpha  rsp+32 = nynz
    # (56 bytes keeps stack 16-byte aligned: 6*8+56=104, +8 retaddr = 112, 112%16=0)

    movq    %rdi, %r10          # nx
    movq    %rsi, %r11          # ny
    movq    %rdx, %r12          # nz
    movq    %rcx, %r13          # iters
    movq    %r8,  %r14          # b
    movq    %r9,  %r15          # x
    movq    112(%rsp), %rbx     # work: 48(pushes)+56(sub)=104, +8 retaddr = 112

    movq    %r10, %rbp
    imulq   %r11, %rbp
    imulq   %r12, %rbp          # n = nx*ny*nz

    movq    %r11, %rax
    imulq   %r12, %rax
    movq    %rax, 32(%rsp)      # nynz = ny*nz

    # ---- initial Ap = A * x, store into ap_vec (= work + 2n) ----
    leaq    (%rbx,%rbp,8), %r9          # p_vec
    leaq    (%r9,%rbp,8), %r8           # ap_vec
    movq    %r15, %rsi                  # IN = x
    movq    %r8,  %rdi                  # OUT = ap_vec
    call    .Lapply

    # r = b - Ap ; p = r
    leaq    (%rbx,%rbp,8), %r9          # p_vec
    leaq    (%r9,%rbp,8), %r8           # ap_vec
    xorq    %rax, %rax
.Linit_rp:
    cmpq    %rbp, %rax
    jge     .Linit_rp_done
    movsd   (%r14,%rax,8), %xmm0
    movsd   (%r8,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rbx,%rax,8)
    movsd   %xmm0, (%r9,%rax,8)
    incq    %rax
    jmp     .Linit_rp
.Linit_rp_done:

    # rr_old = dot(r,r)
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax
.Lrr0:
    cmpq    %rbp, %rax
    jge     .Lrr0_done
    movsd   (%rbx,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Lrr0
.Lrr0_done:
    movsd   %xmm0, 0(%rsp)

    # ======================= main CG loop =======================
.Lmain_loop:
    testq   %r13, %r13
    jle     .Lmain_done

    # Ap = A * p
    leaq    (%rbx,%rbp,8), %rsi         # p_vec
    leaq    (%rsi,%rbp,8), %rdi         # ap_vec
    call    .Lapply

    # pAp = dot(p, Ap)
    leaq    (%rbx,%rbp,8), %r9
    leaq    (%r9,%rbp,8), %r8
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax
.Lpap_loop:
    cmpq    %rbp, %rax
    jge     .Lpap_done
    movsd   (%r9,%rax,8), %xmm1
    movsd   (%r8,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Lpap_loop
.Lpap_done:
    movsd   %xmm0, 16(%rsp)

    # alpha = rr_old / pAp
    movsd   0(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rsp)

    # x += alpha*p ; r -= alpha*Ap
    leaq    (%rbx,%rbp,8), %r9          # p_vec
    leaq    (%r9,%rbp,8), %r8           # ap_vec
    movsd   24(%rsp), %xmm3
    xorq    %rax, %rax
.Lupdate_xr:
    cmpq    %rbp, %rax
    jge     .Lupdate_xr_done
    movsd   (%r9,%rax,8), %xmm0
    mulsd   %xmm3, %xmm0
    addsd   (%r15,%rax,8), %xmm0
    movsd   %xmm0, (%r15,%rax,8)

    movsd   (%r8,%rax,8), %xmm1
    mulsd   %xmm3, %xmm1
    movsd   (%rbx,%rax,8), %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%rbx,%rax,8)

    incq    %rax
    jmp     .Lupdate_xr
.Lupdate_xr_done:

    # rr_new = dot(r,r)
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax
.Lrrnew:
    cmpq    %rbp, %rax
    jge     .Lrrnew_done
    movsd   (%rbx,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Lrrnew
.Lrrnew_done:
    movsd   %xmm0, 8(%rsp)

    # beta = rr_new / rr_old
    movsd   8(%rsp), %xmm0
    movsd   0(%rsp), %xmm1
    divsd   %xmm1, %xmm0

    # p = r + beta*p
    leaq    (%rbx,%rbp,8), %r9          # p_vec
    xorq    %rax, %rax
.Lupdate_p:
    cmpq    %rbp, %rax
    jge     .Lupdate_p_done
    movsd   (%r9,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rbx,%rax,8), %xmm1
    movsd   %xmm1, (%r9,%rax,8)
    incq    %rax
    jmp     .Lupdate_p
.Lupdate_p_done:

    movsd   8(%rsp), %xmm0
    movsd   %xmm0, 0(%rsp)

    decq    %r13
    jmp     .Lmain_loop

.Lmain_done:
    movsd   0(%rsp), %xmm0

    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    # =================================================================
    # Local subroutine: 7-point Laplacian apply.
    # In:  rsi = input vector pointer, rdi = output vector pointer
    # Preserves r10(nx) r11(ny) r12(nz) r13 r14 r15 rbx rbp rsi rdi
    # Clobbers rax rcx rdx r8 r9 xmm0-xmm2
    # NOTE: entered via `call`, so rsp here is caller's rsp - 8.
    #       nynz is stored at caller's rsp+32, i.e. at 40(%rsp) here.
    # =================================================================
.Lapply:
    xorq    %rax, %rax                  # i = 0
.Lap_i:
    cmpq    %r10, %rax
    jge     .Lap_i_done
    xorq    %rcx, %rcx                  # j = 0
.Lap_j:
    cmpq    %r11, %rcx
    jge     .Lap_j_done
    xorq    %rdx, %rdx                  # k = 0
.Lap_k:
    cmpq    %r12, %rdx
    jge     .Lap_k_done

    # idx = (i*ny + j)*nz + k
    movq    %rax, %r8
    imulq   %r11, %r8
    addq    %rcx, %r8
    imulq   %r12, %r8
    addq    %rdx, %r8                   # r8 = idx

    movsd   (%rsi,%r8,8), %xmm1         # center value
    movapd  %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0                # xmm0 = 6 * center

    # neighbor i-1 : idx - nynz, valid if i > 0
    testq   %rax, %rax
    jz      .Lap_skip_im
    movq    %r8, %r9
    subq    40(%rsp), %r9
    movsd   (%rsi,%r9,8), %xmm2
    subsd   %xmm2, %xmm0
.Lap_skip_im:

    # neighbor i+1 : idx + nynz, valid if i+1 < nx
    movq    %rax, %r9
    incq    %r9
    cmpq    %r10, %r9
    jge     .Lap_skip_ip
    movq    %r8, %r9
    addq    40(%rsp), %r9
    movsd   (%rsi,%r9,8), %xmm2
    subsd   %xmm2, %xmm0
.Lap_skip_ip:

    # neighbor j-1 : idx - nz, valid if j > 0
    testq   %rcx, %rcx
    jz      .Lap_skip_jm
    movq    %r8, %r9
    subq    %r12, %r9
    movsd   (%rsi,%r9,8), %xmm2
    subsd   %xmm2, %xmm0
.Lap_skip_jm:

    # neighbor j+1 : idx + nz, valid if j+1 < ny
    movq    %rcx, %r9
    incq    %r9
    cmpq    %r11, %r9
    jge     .Lap_skip_jp
    movq    %r8, %r9
    addq    %r12, %r9
    movsd   (%rsi,%r9,8), %xmm2
    subsd   %xmm2, %xmm0
.Lap_skip_jp:

    # neighbor k-1 : idx - 1, valid if k > 0
    testq   %rdx, %rdx
    jz      .Lap_skip_km
    movq    %r8, %r9
    decq    %r9
    movsd   (%rsi,%r9,8), %xmm2
    subsd   %xmm2, %xmm0
.Lap_skip_km:

    # neighbor k+1 : idx + 1, valid if k+1 < nz
    movq    %rdx, %r9
    incq    %r9
    cmpq    %r12, %r9
    jge     .Lap_skip_kp
    movq    %r8, %r9
    incq    %r9
    movsd   (%rsi,%r9,8), %xmm2
    subsd   %xmm2, %xmm0
.Lap_skip_kp:

    movsd   %xmm0, (%rdi,%r8,8)

    incq    %rdx
    jmp     .Lap_k
.Lap_k_done:
    incq    %rcx
    jmp     .Lap_j
.Lap_j_done:
    incq    %rax
    jmp     .Lap_i
.Lap_i_done:
    ret
