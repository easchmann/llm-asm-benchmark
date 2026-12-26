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

    xorq    %r8, %r8            # r8 = t

.Lt_loop:
    cmpq    %r15, %r8
    jge     .Ldone

    movq    %r12, %rdi          # src = A
    movq    %r13, %rsi          # dst = B
    call    stencil_pass

    movq    %r13, %rdi          # src = B
    movq    %r12, %rsi          # dst = A
    call    stencil_pass

    incq    %r8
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
# Clobbers: rax, rcx, rdx, r9, r10, r11, xmm0-xmm5
# Preserves: rdi? no - we use rdi/rsi as src/dst but need them across
#   row loop, so copy into r12/r13-safe regs... but r12/r13 used by caller
#   for A/B pointers across the whole tsteps loop. We must not clobber
#   r12,r13,r14,r15,r8 (loop counter), rbx is free to use here.
# ---------------------------------------------------------------
.type stencil_pass,@function
stencil_pass:
    push    %rbx
    push    %rbp
    push    %r9
    push    %r10
    push    %r11

    movq    %rdi, %rbx           # rbx = src
    movq    %rsi, %rbp           # rbp = dst

    movq    %r14, %r9
    subq    $1, %r9               # r9 = n-1 (exclusive upper bound for i,j)

    movq    $1, %r10              # r10 = i

.Lrow_loop:
    cmpq    %r9, %r10
    jge     .Lrow_done

    # rowbase = i*n
    movq    %r10, %rax
    imulq   %r14, %rax            # rax = i*n

    leaq    (%rbx,%rax,8), %r11       # r11 = &src[i*n]   (center row ptr)
    leaq    (%rbp,%rax,8), %rsi       # rsi = &dst[i*n]   (center row ptr, dst)

    movq    %r14, %rcx
    shlq    $3, %rcx                   # rcx = n*8 bytes (row stride)

    movq    %r11, %rdx
    subq    %rcx, %rdx                 # rdx = &src[(i-1)*n]  (up row)
    movq    %r11, %rax
    addq    %rcx, %rax                 # rax = &src[(i+1)*n]  (down row)

    # Now: r11 = center src row ptr, rsi = dst row ptr,
    #      rdx = up src row ptr, rax = down src row ptr
    # Inner loop over j = 1 .. n-2
    movq    $1, %rcx                   # rcx = j

    # Compute vector loop bound: last j such that j+3 <= n-2, i.e. process 4 doubles at a time
.Linner_setup:
    movq    %r14, %r8
    # we need n-1 again for j bound but r8 is reserved for t! Use r9 (already holds n-1, same bound reused safely since it's the row bound value equal for columns too)
    # r9 already = n-1, valid upper bound for j as well.

.Lcol_loop4:
    # check if rcx+4 <= n-1  (i.e. rcx+3 < n-1, process 4 at once)
    movq    %rcx, %r8
    addq    $4, %r8
    cmpq    %r9, %r8
    jg      .Lcol_loop1

    # load center[j..j+3], left[j-1..j+2], right[j+1..j+4], up[j..j+3], down[j..j+3]
    vmovupd (%r11,%rcx,8), %ymm0        # center
    vmovupd -8(%r11,%rcx,8), %ymm1      # left (j-1)
    vmovupd 8(%r11,%rcx,8), %ymm2       # right (j+1)
    vmovupd (%rdx,%rcx,8), %ymm3        # up
    vmovupd (%rax,%rcx,8), %ymm4        # down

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
    cmpq    %r9, %rcx
    jge     .Lcol_done

    movsd   (%r11,%rcx,8), %xmm0        # center
    movsd   -8(%r11,%rcx,8), %xmm1      # left
    addsd   %xmm1, %xmm0
    movsd   8(%r11,%rcx,8), %xmm1       # right
    addsd   %xmm1, %xmm0
    movsd   (%rdx,%rcx,8), %xmm1        # up
    addsd   %xmm1, %xmm0
    movsd   (%rax,%rcx,8), %xmm1        # down
    addsd   %xmm1, %xmm0

    movsd   .Lpt2(%rip), %xmm1
    mulsd   %xmm1, %xmm0

    movsd   %xmm0, (%rsi,%rcx,8)

    incq    %rcx
    jmp     .Lcol_loop1

.Lcol_done:
    incq    %r10
    jmp     .Lrow_loop

.Lrow_done:
    vzeroupper
    pop     %r11
    pop     %r10
    pop     %r9
    pop     %rbp
    pop     %rbx
    ret

.align 8
.Lpt2:
    .quad 0x3FC999999999999A   # 0.2 in IEEE754 double
