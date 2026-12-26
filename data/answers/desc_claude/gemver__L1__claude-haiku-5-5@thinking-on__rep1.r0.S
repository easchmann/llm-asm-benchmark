# gemver for x86-64 Linux (System V ABI), GNU as, AT&T syntax
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Register arguments: rdi=n, xmm0=alpha, xmm1=beta, rsi=A,
#                     rdx=u1, rcx=v1, r8=u2, r9=v2
# Stack arguments (after pushing rbp): w=16(%rbp), x=24(%rbp),
#                     y=32(%rbp), z=40(%rbp)
#
# Uses only SSE2/AVX/AVX2 (no FMA, no AVX-512). Makes no calls.

    .text
    .globl gemver
    .type gemver, @function
gemver:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp                 # keep 16-byte alignment for the temp area

    mov  %rdi, %rbx               # rbx = n
    vmovapd %xmm0, %xmm14         # xmm14 = alpha (scalar)
    vmovapd %xmm1, %xmm15         # xmm15 = beta  (scalar)

    # Allocate temporary array tmp[n] (doubles) on the stack.
    lea  15(,%rbx,8), %rax
    and  $-16, %rax
    sub  %rax, %rsp
    mov  %rsp, %r15               # r15 = tmp

    # ------------------------------------------------------------
    # Phase 1: A[i][j] = (A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j]
    # ------------------------------------------------------------
    mov  %rbx, %r12
    and  $-4, %r12                # vector limit for j
    xor  %r10, %r10               # i = 0
.Lp1_row:
    cmp  %rbx, %r10
    jge  .Lp1_done
    vbroadcastsd (%rdx,%r10,8), %ymm2     # u1[i]
    vbroadcastsd (%r8,%r10,8), %ymm3      # u2[i]
    mov  %r10, %r11
    imul %rbx, %r11
    lea  (%rsi,%r11,8), %r11              # &A[i][0]
    xor  %eax, %eax                       # j = 0
.Lp1_vec:
    cmp  %r12, %rax
    jge  .Lp1_tail
    vmovupd (%r11,%rax,8), %ymm6          # A[i][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm4          # v1[j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4           # u1[i]*v1[j]
    vaddpd  %ymm4, %ymm6, %ymm6           # A + u1*v1
    vmovupd (%r9,%rax,8), %ymm5           # v2[j..j+3]
    vmulpd  %ymm3, %ymm5, %ymm5           # u2[i]*v2[j]
    vaddpd  %ymm5, %ymm6, %ymm6           # (A + u1*v1) + u2*v2
    vmovupd %ymm6, (%r11,%rax,8)
    add  $4, %rax
    jmp  .Lp1_vec
.Lp1_tail:
    cmp  %rbx, %rax
    jge  .Lp1_next
    vmovsd (%r11,%rax,8), %xmm6
    vmovsd (%rcx,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm6, %xmm6
    vmovsd (%r9,%rax,8), %xmm5
    vmulsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%r11,%rax,8)
    inc  %rax
    jmp  .Lp1_tail
.Lp1_next:
    inc  %r10
    jmp  .Lp1_row
.Lp1_done:

    mov  %rsi, %r12                       # r12 = A base (from here on)

    # ------------------------------------------------------------
    # Phase 2a: tmp[i] = sum_j A[j][i]*y[j]   (j ascending)
    # ------------------------------------------------------------
    mov  32(%rbp), %r13                   # r13 = y
    mov  24(%rbp), %r14                   # r14 = x

    xor  %rax, %rax
.Lz_loop:
    cmp  %rbx, %rax
    jge  .Lz_done
    movq $0, (%r15,%rax,8)
    inc  %rax
    jmp  .Lz_loop
.Lz_done:

    mov  %rbx, %r8
    and  $-4, %r8                         # vector limit for i
    xor  %r10, %r10                       # j = 0
.Lp2_row:
    cmp  %rbx, %r10
    jge  .Lp2_done
    vbroadcastsd (%r13,%r10,8), %ymm2     # y[j]
    mov  %r10, %r11
    imul %rbx, %r11
    lea  (%r12,%r11,8), %r11              # &A[j][0]
    xor  %eax, %eax                       # i = 0
.Lp2_vec:
    cmp  %r8, %rax
    jge  .Lp2_tail
    vmovupd (%r11,%rax,8), %ymm3          # A[j][i..i+3]
    vmulpd  %ymm2, %ymm3, %ymm3           # A[j][i]*y[j]
    vmovupd (%r15,%rax,8), %ymm4          # tmp[i..i+3]
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%rax,8)
    add  $4, %rax
    jmp  .Lp2_vec
.Lp2_tail:
    cmp  %rbx, %rax
    jge  .Lp2_next
    vmovsd (%r11,%rax,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vmovsd (%r15,%rax,8), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%r15,%rax,8)
    inc  %rax
    jmp  .Lp2_tail
.Lp2_next:
    inc  %r10
    jmp  .Lp2_row
.Lp2_done:

    # ------------------------------------------------------------
    # Phase 2b: x[i] = x[i] + beta*tmp[i]
    # ------------------------------------------------------------
    vbroadcastsd %xmm15, %ymm13           # ymm13 = beta (all lanes)
    xor  %eax, %eax
.Lx2_vec:
    cmp  %r8, %rax
    jge  .Lx2_tail
    vmovupd (%r15,%rax,8), %ymm3
    vmulpd  %ymm13, %ymm3, %ymm3          # beta*tmp
    vmovupd (%r14,%rax,8), %ymm4          # x
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    add  $4, %rax
    jmp  .Lx2_vec
.Lx2_tail:
    cmp  %rbx, %rax
    jge  .Lx2_done
    vmovsd (%r15,%rax,8), %xmm3
    vmulsd %xmm15, %xmm3, %xmm3
    vmovsd (%r14,%rax,8), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    inc  %rax
    jmp  .Lx2_tail
.Lx2_done:

    # ------------------------------------------------------------
    # Phase 3: x[i] = x[i] + z[i]
    # ------------------------------------------------------------
    mov  40(%rbp), %r13                   # r13 = z
    xor  %eax, %eax
.Lx3_vec:
    cmp  %r8, %rax
    jge  .Lx3_tail
    vmovupd (%r14,%rax,8), %ymm3
    vaddpd  (%r13,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rax,8)
    add  $4, %rax
    jmp  .Lx3_vec
.Lx3_tail:
    cmp  %rbx, %rax
    jge  .Lx3_done
    vmovsd (%r14,%rax,8), %xmm3
    vaddsd (%r13,%rax,8), %xmm3, %xmm3
    vmovsd %xmm3, (%r14,%rax,8)
    inc  %rax
    jmp  .Lx3_tail
.Lx3_done:

    # ------------------------------------------------------------
    # Phase 4: w[i] = w[i] + alpha * sum_j A[i][j]*x[j]
    # (vector partial sums over j; rounding may differ slightly
    #  from strict left-to-right summation)
    # ------------------------------------------------------------
    mov  16(%rbp), %r13                   # r13 = w
    xor  %r10, %r10                       # i = 0
.Lp4_row:
    cmp  %rbx, %r10
    jge  .Lp4_done
    mov  %r10, %r11
    imul %rbx, %r11
    lea  (%r12,%r11,8), %r11              # &A[i][0]
    vxorpd %ymm5, %ymm5, %ymm5            # vector accumulator
    xor  %eax, %eax
.Lp4_vec:
    cmp  %r8, %rax
    jge  .Lp4_vred
    vmovupd (%r11,%rax,8), %ymm3
    vmulpd  (%r14,%rax,8), %ymm3, %ymm3   # A[i][j]*x[j]
    vaddpd  %ymm3, %ymm5, %ymm5
    add  $4, %rax
    jmp  .Lp4_vec
.Lp4_vred:
    vextractf128 $1, %ymm5, %xmm6
    vaddpd  %xmm6, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5           # low lane = horizontal sum
.Lp4_tail:
    cmp  %rbx, %rax
    jge  .Lp4_end
    vmovsd (%r11,%rax,8), %xmm3
    vmulsd (%r14,%rax,8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm5, %xmm5
    inc  %rax
    jmp  .Lp4_tail
.Lp4_end:
    vmulsd  %xmm14, %xmm5, %xmm5          # alpha * sum
    vaddsd  (%r13,%r10,8), %xmm5, %xmm5   # + w[i]
    vmovsd  %xmm5, (%r13,%r10,8)
    inc  %r10
    jmp  .Lp4_row
.Lp4_done:

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    vzeroupper
    lea  -40(%rbp), %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
