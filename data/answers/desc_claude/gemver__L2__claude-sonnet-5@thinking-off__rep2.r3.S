.text
.globl gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x, const double *y,
#             const double *z)
#
# Entry: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
# Stack args at entry: 8(%rsp)=w 16(%rsp)=x 24(%rsp)=y 32(%rsp)=z

gemver:
    # First, read the stack-passed args using rax/r10/r11 (caller-saved, safe)
    movq    8(%rsp), %r10        # w
    movq    16(%rsp), %r11       # x
    movq    24(%rsp), %rax       # y

    # Now save all callee-saved registers we intend to use, BEFORE clobbering them.
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # Stack is now 16-byte aligned again (6 pushes + return addr = 7*8=56 bytes from
    # a 16-aligned incoming rsp... original rsp at entry was 16-aligned minus 8 for
    # return address, i.e. rsp%16==8 at function entry per SysV ABI). We don't rely on
    # strict alignment for correctness of our own loads/stores (we use unaligned vmovupd).

    # Read z from its original stack location: it was at 32(%rsp) relative to entry
    # rsp (before any pushes). We've done 6 pushes (48 bytes) after entry, so now it's
    # at 32+48 = 80 from current rsp.
    movq    80(%rsp), %rbx        # z (rbx now safely reused; original saved above)

    sub     $96, %rsp
    movq    %rsp, %r12          # our local frame pointer

    movsd   %xmm0, 0(%r12)      # alpha
    movsd   %xmm1, 8(%r12)      # beta
    movq    %rdi, 16(%r12)      # n
    movq    %rsi, 24(%r12)      # A
    movq    %rdx, 32(%r12)      # u1
    movq    %rcx, 40(%r12)      # v1
    movq    %r8,  48(%r12)      # u2
    movq    %r9,  56(%r12)      # v2
    movq    %r10, 64(%r12)      # w
    movq    %r11, 72(%r12)      # x
    movq    %rax, 80(%r12)      # y
    movq    %rbx, 88(%r12)      # z

    movq    16(%r12), %r13      # n
    testq   %r13, %r13
    jle     .Lfinish

    # ================= Step 1: A = A + u1*v1^T + u2*v2^T =================
    movq    24(%r12), %r14      # A
    movq    32(%r12), %r15      # u1
    movq    40(%r12), %rbp      # v1
    movq    48(%r12), %r8       # u2
    movq    56(%r12), %r9       # v2

    xorq    %rcx, %rcx
.Ls1_i:
    cmpq    %r13, %rcx
    jge     .Ls1_done
    vmovsd  (%r15,%rcx,8), %xmm2
    vmovsd  (%r8,%rcx,8), %xmm3
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    movq    %rcx, %rdx
    imulq   %r13, %rdx
    leaq    (%r14,%rdx,8), %r10

    xorq    %rdx, %rdx
.Ls1_j:
    movq    %r13, %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .Ls1_j_tail
    vmovupd (%rbp,%rdx,8), %ymm4
    vmovupd (%r9,%rdx,8), %ymm5
    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd (%r10,%rdx,8), %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%r10,%rdx,8)
    addq    $4, %rdx
    jmp     .Ls1_j
.Ls1_j_tail:
    cmpq    %r13, %rdx
    jge     .Ls1_j_done
    vmovsd  (%rbp,%rdx,8), %xmm4
    vmovsd  (%r9,%rdx,8), %xmm5
    mulsd   %xmm2, %xmm4
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    vmovsd  (%r10,%rdx,8), %xmm6
    addsd   %xmm4, %xmm6
    vmovsd  %xmm6, (%r10,%rdx,8)
    incq    %rdx
    jmp     .Ls1_j_tail
.Ls1_j_done:
    incq    %rcx
    jmp     .Ls1_i
.Ls1_done:

    # ================= Step 2: x = x + beta * (A^T y) + z =================
    movq    16(%r12), %r13      # n
    movq    %r13, %rax
    shlq    $3, %rax
    addq    $63, %rax
    andq    $-32, %rax
    movq    %rsp, %r9           # save current rsp before allocating tmp
    subq    %rax, %rsp
    movq    %rsp, %r10          # tmp base (double array of length n, plus slack)

    xorq    %rcx, %rcx
.Lz_tmp:
    cmpq    %r13, %rcx
    jge     .Lz_tmp_done
    movq    %r13, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Lz_tmp_tail
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rcx,8)
    addq    $4, %rcx
    jmp     .Lz_tmp
.Lz_tmp_tail:
    cmpq    %r13, %rcx
    jge     .Lz_tmp_done
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r10,%rcx,8)
    incq    %rcx
    jmp     .Lz_tmp_tail
.Lz_tmp_done:

    movq    24(%r12), %r14      # A
    movq    80(%r12), %rbx      # y
    xorq    %rcx, %rcx
.Ls2_i:
    cmpq    %r13, %rcx
    jge     .Ls2_i_done
    vmovsd  (%rbx,%rcx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    movq    %rcx, %rdx
    imulq   %r13, %rdx
    leaq    (%r14,%rdx,8), %r15 # &A[i*n]

    xorq    %rdx, %rdx
.Ls2_j:
    movq    %r13, %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .Ls2_j_tail
    vmovupd (%r15,%rdx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r10,%rdx,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r10,%rdx,8)
    addq    $4, %rdx
    jmp     .Ls2_j
.Ls2_j_tail:
    cmpq    %r13, %rdx
    jge     .Ls2_j_done
    vmovsd  (%r15,%rdx,8), %xmm4
    mulsd   %xmm2, %xmm4
    vmovsd  (%r10,%rdx,8), %xmm5
    addsd   %xmm4, %xmm5
    vmovsd  %xmm5, (%r10,%rdx,8)
    incq    %rdx
    jmp     .Ls2_j_tail
.Ls2_j_done:
    incq    %rcx
    jmp     .Ls2_i
.Ls2_i_done:

    # x[j] = x[j] + beta*tmp[j] + z[j]
    vmovsd  8(%r12), %xmm1       # beta
    vbroadcastsd %xmm1, %ymm1
    movq    72(%r12), %rax       # x
    movq    88(%r12), %rbx       # z

    xorq    %rcx, %rcx
.Ls2_x:
    cmpq    %r13, %rcx
    jge     .Ls2_x_done
    movq    %r13, %rdx
    subq    %rcx, %rdx
    cmpq    $4, %rdx
    jl      .Ls2_x_tail
    vmovupd (%r10,%rcx,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vmovupd (%rbx,%rcx,8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd (%rax,%rcx,8), %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%rax,%rcx,8)
    addq    $4, %rcx
    jmp     .Ls2_x
.Ls2_x_tail:
    cmpq    %r13, %rcx
    jge     .Ls2_x_done
    vmovsd  (%r10,%rcx,8), %xmm4
    mulsd   %xmm1, %xmm4
    vmovsd  (%rbx,%rcx,8), %xmm5
    addsd   %xmm5, %xmm4
    vmovsd  (%rax,%rcx,8), %xmm6
    addsd   %xmm4, %xmm6
    vmovsd  %xmm6, (%rax,%rcx,8)
    incq    %rcx
    jmp     .Ls2_x_tail
.Ls2_x_done:

    # Deallocate tmp buffer
    movq    %r9, %rsp

    # ================= Step 3: w = w + alpha * A * x =================
    movq    16(%r12), %r13      # n
    movq    24(%r12), %r14      # A
    movq    72(%r12), %rbx      # x
    movq    64(%r12), %r15      # w
    vmovsd  0(%r12), %xmm0      # alpha (scalar)

    xorq    %rcx, %rcx          # i
.Ls3_i:
    cmpq    %r13, %rcx
    jge     .Ls3_done
    movq    %rcx, %rdx
    imulq   %r13, %rdx
    leaq    (%r14,%rdx,8), %r8  # &A[i*n]

    vxorpd  %ymm2, %ymm2, %ymm2 # accumulator vector
    xorpd   %xmm3, %xmm3        # scalar tail accumulator
    xorq    %rdx, %rdx
.Ls3_j:
    movq    %r13, %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .Ls3_j_tail
    vmovupd (%r8,%rdx,8), %ymm4
    vmovupd (%rbx,%rdx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $4, %rdx
    jmp     .Ls3_j
.Ls3_j_tail:
    cmpq    %r13, %rdx
    jge     .Ls3_j_done
    vmovsd  (%r8,%rdx,8), %xmm4
    vmovsd  (%rbx,%rdx,8), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm3
    incq    %rdx
    jmp     .Ls3_j_tail
.Ls3_j_done:
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    haddpd  %xmm2, %xmm2
    addsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    vmovsd  (%r15,%rcx,8), %xmm4
    addsd   %xmm2, %xmm4
    vmovsd  %xmm4, (%r15,%rcx,8)

    incq    %rcx
    jmp     .Ls3_i
.Ls3_done:

.Lfinish:
    add     $96, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret

.size gemver, .-gemver
