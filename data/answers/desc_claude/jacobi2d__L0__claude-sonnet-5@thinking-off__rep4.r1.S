# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V AMD64: rdi=tsteps, rsi=n, rdx=A, rcx=B
.text
.globl jacobi2d
.type jacobi2d,@function

jacobi2d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    cmpq    $3, %rsi
    jl      .Ldone

    movq    %rdi, %r15          # r15 = tsteps
    movq    %rsi, %r14          # r14 = n
    movq    %rdx, %r12          # r12 = A
    movq    %rcx, %r13          # r13 = B

    xorq    %rbp, %rbp          # rbp = t  (use rbp instead of r8)

.Lt_loop:
    cmpq    %r15, %rbp
    jge     .Ldone

    pushq   %rbp                # save t across calls (stencil_pass pushes/pops rbp too, but be safe)

    movq    %r12, %rdi          # src = A
    movq    %r13, %rsi          # dst = B
    call    stencil_pass

    movq    %r13, %rdi          # src = B
    movq    %r12, %rsi          # dst = A
    call    stencil_pass

    popq    %rbp

    incq    %rbp
    jmp     .Lt_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

# ---------------------------------------------------------------
# stencil_pass(double *src /*rdi*/, double *dst /*rsi*/)
# Uses global n in %r14 (must not be clobbered).
# dst[i*n+j] = 0.2*(src[i*n+j] + src[i*n+j-1] + src[i*n+j+1]
#                    + src[(i+1)*n+j] + src[(i-1)*n+j])
# for i,j in [1, n-2]
#
# Must not clobber: r12,r13,r14,r15 (caller globals), and must preserve
# the caller's saved %rbp on the stack (we push/pop our own regs, fine
# since caller already pushed t before call).
# ---------------------------------------------------------------
.type stencil_pass,@function
stencil_pass:
    push    %rbx
    push    %r9
    push    %r10
    push    %r11

    movq    %rdi, %rbx           # rbx = src
    # rsi already holds dst; keep using rsi directly as dst base is fine
    # but we need rsi later for other purposes, so copy
    movq    %rsi, %r11            # temporarily hold dst in r11 (will move to stable reg)
    # Actually we need several scratch regs; let's allocate carefully:
    #   rbx = src base
    #   r11 -> will be reused below, so stash dst elsewhere
    pushq   %r11                  # save dst on stack temporarily
    popq    %r9                   # r9 = dst base  (just move via stack, cheap)

    movq    %r14, %r10
    subq    $1, %r10              # r10 = n-1 (exclusive upper bound for i,j)

    movq    $1, %rax              # rax = i

.Lrow_loop:
    cmpq    %r10, %rax
    jge     .Lrow_done

    # rowbase = i*n
    movq    %rax, %r11
    imulq   %r14, %r11            # r11 = i*n

    pushq   %rax                  # save i (we need rax for arithmetic below)

    leaq    (%rbx,%r11,8), %rdx       # rdx = &src[i*n]   (center row ptr)
    leaq    (%r9,%r11,8), %rsi        # rsi = &dst[i*n]   (center row ptr, dst)

    movq    %r14, %rcx
    shlq    $3, %rcx                   # rcx = n*8 bytes (row stride)

    movq    %rdx, %rdi
    subq    %rcx, %rdi                 # rdi = &src[(i-1)*n]  (up row)
    movq    %rdx, %r11
    addq    %rcx, %r11                 # r11 = &src[(i+1)*n]  (down row)

    # Now: rdx = center src row ptr, rsi = dst row ptr,
    #      rdi = up src row ptr, r11 = down src row ptr
    # Inner loop over j = 1 .. n-2
    movq    $1, %rcx                   # rcx = j

.Lcol_loop4:
    movq    %rcx, %rax
    addq    $4, %rax
    cmpq    %r10, %rax
    jg      .Lcol_loop1

    vmovupd (%rdx,%rcx,8), %ymm0        # center
    vmovupd -8(%rdx,%rcx,8), %ymm1      # left (j-1)
    vmovupd 8(%rdx,%rcx,8), %ymm2       # right (j+1)
    vmovupd (%rdi,%rcx,8), %ymm3        # up
    vmovupd (%r11,%rcx,8), %ymm4        # down

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    vbroadcastsd .Lpt2(%rip), %ymm5
    vmulpd  %ymm5, %ymm0, %ymm0

    vmovupd %ymm0, (%rsi,%rcx,8)

    addq    $4, %rcx
    jmp     .Lcol_loop4

.Lcol_loop1:
    cmpq    %r10, %rcx
    jge     .Lcol_done

    movsd   (%rdx,%rcx,8), %xmm0        # center
    movsd   -8(%rdx,%rcx,8), %xmm1      # left
    addsd   %xmm1, %xmm0
    movsd   8(%rdx,%rcx,8), %xmm1       # right
    addsd   %xmm1, %xmm0
    movsd   (%rdi,%rcx,8), %xmm1        # up
    addsd   %xmm1, %xmm0
    movsd   (%r11,%rcx,8), %xmm1        # down
    addsd   %xmm1, %xmm0

    movsd   .Lpt2(%rip), %xmm1
    mulsd   %xmm1, %xmm0

    movsd   %xmm0, (%rsi,%rcx,8)

    incq    %rcx
    jmp     .Lcol_loop1

.Lcol_done:
    popq    %rax                   # restore i
    incq    %rax
    jmp     .Lrow_loop

.Lrow_done:
    vzeroupper
    pop     %r11
    pop     %r10
    pop     %r9
    pop     %rbx
    ret

.align 8
.Lpt2:
    .quad 0x3FC999999999999A   # 0.2 in IEEE754 double
