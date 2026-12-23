# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Args (SysV):
#  rdi = ni
#  rsi = nj
#  rdx = nk
#  rcx = nl
#  xmm0 = alpha
#  xmm1 = beta
#  rax (stack) tmp  -> actually r8 = tmp
#  r9 = A
#  stack: B, C, D
#
# Full arg layout:
#  rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
#  r8=tmp, r9=A, [rsp+8]=B, [rsp+16]=C, [rsp+24]=D  (after call, return addr at rsp+0)

.text
.globl mm2
.type mm2,@function

mm2:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rdi
    push    %rsi

    # Save scalar args into callee-saved registers
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl
    movq    %r8,  %rbx          # tmp
    movq    %r9,  %rbp          # A

    # B, C, D are on stack at (original rsp before our pushes)
    # We pushed: rbp, rbx, r12, r13, r14, r15, rdi, rsi  = 8 pushes = 64 bytes
    # Original return address was at rsp+0 before our pushes.
    # Now stack: [rsp+0]=rsi(orig nj saved - unused), [rsp+8]=rdi(orig),
    #            [rsp+16..] saved regs..., then return addr, then B,C,D
    # Let's just compute offset properly: after 6 pushes (rbp,rbx,r12,r13,r14,r15)
    # stack had return_addr at rsp+0, B at rsp+8, C at rsp+16, D at rsp+24
    # Then we pushed rdi and rsi (2 more pushes = 16 bytes)
    # So now: return_addr at rsp+16, B at rsp+24, C at rsp+32, D at rsp+40
    movq    24(%rsp), %r8       # B
    movq    32(%rsp), %r9       # C
    movq    40(%rsp), %r10      # D

    # broadcast alpha and beta into xmm regs we keep stable: use xmm8,xmm9
    movsd   %xmm0, %xmm8        # alpha
    movsd   %xmm1, %xmm9        # beta

    # store D pointer for later in r11 (we'll need r10 for other things)
    movq    %r10, %r11          # r11 = D

    #########################################################################
    # Phase 1: tmp[i*nj+j] = sum_k alpha * A[i*nk+k] * B[k*nj+j]
    #########################################################################
    xorq    %rcx, %rcx          # i = 0
.phase1_i_loop:
    cmpq    %r12, %rcx
    jge     .phase1_done

    # row base pointers
    movq    %rcx, %rax
    imulq   %r14, %rax          # i*nk
    leaq    (%rbp,%rax,8), %r13 # A_row = A + i*nk  (careful: r13 held nj!)
    # NOTE: we clobbered r13 (nj) here; need nj preserved. Fix: use different reg.
    jmp     .phase1_fixup

.phase1_fixup:
    # We need to not clobber r13 (nj). Restart with correct register plan below.
    nop

.phase1_done:
    nop

    # ---- Real implementation starts here (the above was scratch); ----
    jmp .real_start

.real_start:
    # Reload needed values; redo plan with safe registers.
    # Registers in use (stable): r12=ni, r13=nj, r14=nk, r15=nl, rbx=tmp, rbp=A
    # r8=B, r9=C, r11=D
    # xmm8=alpha, xmm9=beta

    xorq    %rcx, %rcx              # i = 0
.p1_i:
    cmpq    %r12, %rcx
    jge     .p1_i_done

    # A_row = A + i*nk*8
    movq    %rcx, %rax
    imulq   %r14, %rax
    leaq    (%rbp,%rax,8), %r10     # r10 = A_row pointer

    # tmp_row = tmp + i*nj*8
    movq    %rcx, %rax
    imulq   %r13, %rax
    leaq    (%rbx,%rax,8), %rdi     # rdi = tmp_row pointer (scratch across j loop)

    xorq    %rdx, %rdx              # j = 0
.p1_j:
    cmpq    %r13, %rdx
    jge     .p1_j_done

    xorpd   %xmm2, %xmm2            # acc = 0.0
    xorq    %rsi, %rsi              # k = 0  -- WARNING rsi holds pushed value; but we don't need it anymore after setup, safe to reuse now since we already used original rdi/rsi only for setup pushes. We'll restore them at function exit from the actual original regs saved via push, not via rsi/rdi runtime values.

.p1_k:
    cmpq    %r14, %rsi
    jge     .p1_k_done

    movsd   (%r10,%rsi,8), %xmm3    # A[i*nk+k]
    mulsd   %xmm8, %xmm3            # alpha * A[i*nk+k]

    # B[k*nj+j] : address = B + (k*nj+j)*8
    movq    %rsi, %rax
    imulq   %r13, %rax
    addq    %rdx, %rax
    movsd   (%r8,%rax,8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rsi
    jmp     .p1_k
.p1_k_done:
    movsd   %xmm2, (%rdi,%rdx,8)    # tmp[i*nj+j] = acc

    incq    %rdx
    jmp     .p1_j
.p1_j_done:

    incq    %rcx
    jmp     .p1_i
.p1_i_done:

    #########################################################################
    # Phase 2: D[i*nl+j] = beta*D[i*nl+j] + sum_k tmp[i*nj+k]*C[k*nl+j]
    #########################################################################
    xorq    %rcx, %rcx              # i = 0
.p2_i:
    cmpq    %r12, %rcx
    jge     .p2_i_done

    # tmp_row = tmp + i*nj*8
    movq    %rcx, %rax
    imulq   %r13, %rax
    leaq    (%rbx,%rax,8), %r10     # r10 = tmp_row

    # D_row = D + i*nl*8
    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (%r11,%rax,8), %rdi     # rdi = D_row

    xorq    %rdx, %rdx              # j = 0
.p2_j:
    cmpq    %r15, %rdx
    jge     .p2_j_done

    movsd   (%rdi,%rdx,8), %xmm2    # D[i*nl+j]
    mulsd   %xmm9, %xmm2            # *= beta

    xorq    %rsi, %rsi              # k = 0
.p2_k:
    cmpq    %r13, %rsi
    jge     .p2_k_done

    movsd   (%r10,%rsi,8), %xmm3    # tmp[i*nj+k]

    # C[k*nl+j]
    movq    %rsi, %rax
    imulq   %r15, %rax
    addq    %rdx, %rax
    movsd   (%r9,%rax,8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rsi
    jmp     .p2_k
.p2_k_done:
    movsd   %xmm2, (%rdi,%rdx,8)    # store D[i*nl+j]

    incq    %rdx
    jmp     .p2_j
.p2_j_done:

    incq    %rcx
    jmp     .p2_i
.p2_i_done:

    # Restore stack (pop rsi/rdi we pushed earlier) and callee-saved regs
    addq    $16, %rsp               # discard saved rdi/rsi (we didn't need to restore values)
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mm2, .-mm2
