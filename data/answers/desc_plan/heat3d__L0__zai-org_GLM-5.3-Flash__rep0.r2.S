# heat3d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
#
# 4-wide AVX vectorization of the unit-stride k loop, with 2-wide (xmm)
# and scalar tails.  One timestep = two sweeps (A->B then B->A).  The
# sweep body is written once; the src/dst base pointers (rbx/r12) are
# exchanged before every sweep.  rbx/r12 are initialized pre-swapped
# (rbx = B, r12 = A) so the first xchg makes sweep 1 go A->B.
#
# Register map:
#   rbx : src base pointer, at (1,1,1) of current src array (callee-saved)
#   r12 : dst base pointer, at (1,1,1) of current dst array (callee-saved)
#   r13 :  istep = 8*n*n          (i+1 element at (%rsi,%r13))
#   r14 :  jstep = 8*n            (j+1 element at (%rsi,%r14))
#   rbp : -istep                  (i-1 element at (%rsi,%rbp))
#   r15 : kcount = n-2 (>= 1)
# Scratch:
#   rdi : sweep counter (2*tsteps)
#   rdx : -jstep                  (j-1 element at (%rsi,%rdx))
#   rax : dst k pointer
#   rcx : k counter
#   rsi : src k pointer
#   r8  : i counter, r9 : j counter
#   r10 : src j-level pointer (at (i,j,1)), r11 : dst j-level pointer

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov %rsi, %r14
    shl $3, %r14                 # r14 = jstep = 8*n
    mov %rsi, %r13
    imul %r14, %r13              # r13 = istep = 8*n*n
    mov %r13, %rbp
    neg %rbp                     # rbp = -istep
    mov %rsi, %rax
    imul %rsi, %rax              # n*n
    add %rsi, %rax
    inc %rax                     # n*n + n + 1 = offset of element (1,1,1)
    shl $3, %rax                 # in bytes
    add %rax, %rdx
    add %rax, %rcx               # rdx -> A(1,1,1), rcx -> B(1,1,1)
    mov %rcx, %rbx               # rbx = B interior pointer (pre-swapped)
    mov %rdx, %r12               # r12 = A interior pointer
    mov %r14, %rdx
    neg %rdx                     # rdx = -jstep
    mov %rsi, %r15
    sub $2, %r15                 # r15 = kcount = n - 2 (>= 1)
    add %rdi, %rdi               # rdi = 2*tsteps sweeps

    vmovapd .Lc2(%rip), %ymm0    # {2.0 x4}; low xmm half used by tails
    vmovapd .Lc125(%rip), %ymm1  # {0.125 x4}; low xmm half used by tails

.Lsweep:
    xchg %rbx, %r12              # exchange src/dst roles before every sweep
    mov %rbx, %r10               # r10 = src j-level pointer (at (1,1,1))
    mov %r12, %r11               # r11 = dst j-level pointer (at (1,1,1))
    mov %r15, %r8                # i counter = n - 2, i = 1..n-2

.Li:
    mov %r15, %r9                # j counter = n - 2, j = 1..n-2
.Lj:
    mov %r10, %rsi               # rsi = src k pointer (at (i,j,1))
    mov %r11, %rax               # rax = dst k pointer
    mov %r15, %rcx               # rcx = k counter = kcount

    cmp $4, %rcx
    jb .Lkpartial
.Lkv:                            # 4-wide AVX body: k, k+1, k+2, k+3
    vmovupd (%rsi), %ymm2        # center c
    vmovupd 8(%rsi), %ymm3       # k+1
    vmovupd -8(%rsi), %ymm4      # k-1
    vmovupd (%rsi,%r14), %ymm5   # j+1
    vmovupd (%rsi,%rdx), %ymm6   # j-1
    vmovupd (%rsi,%r13), %ymm7   # i+1
    vmovupd (%rsi,%rbp), %ymm8   # i-1
    vaddpd %ymm2, %ymm2, %ymm9   # two_c = c + c (exact)
    vsubpd %ymm9, %ymm3, %ymm3   # (k+1) - 2c
    vaddpd %ymm4, %ymm3, %ymm3   #          + (k-1)
    vsubpd %ymm9, %ymm5, %ymm5   # (j+1) - 2c
    vaddpd %ymm6, %ymm5, %ymm5   #          + (j-1)
    vsubpd %ymm9, %ymm7, %ymm7   # (i+1) - 2c
    vaddpd %ymm8, %ymm7, %ymm7   #          + (i-1)
    vaddpd %ymm5, %ymm3, %ymm10  # kterm + jterm
    vaddpd %ymm7, %ymm10, %ymm10 # + iterm
    vmulpd %ymm1, %ymm10, %ymm10 # * 0.125 (exact, same value as C)
    vaddpd %ymm2, %ymm10, %ymm10 # + center
    vmovupd %ymm10, (%rax)
    add $32, %rsi
    add $32, %rax
    sub $4, %rcx
    cmp $4, %rcx
    jae .Lkv

.Lkpartial:                      # rcx = kcount mod 4 (0..3)
    test $2, %cl
    jz .Lkone
.Lktwo:                          # exactly 2 elements left: 128-bit kernel
    vmovupd (%rsi), %xmm2
    vmovupd 8(%rsi), %xmm3
    vmovupd -8(%rsi), %xmm4
    vmovupd (%rsi,%r14), %xmm5
    vmovupd (%rsi,%rdx), %xmm6
    vmovupd (%rsi,%r13), %xmm7
    vmovupd (%rsi,%rbp), %xmm8
    vaddpd %xmm2, %xmm2, %xmm9
    vsubpd %xmm9, %xmm3, %xmm3
    vaddpd %xmm4, %xmm3, %xmm3
    vsubpd %xmm9, %xmm5, %xmm5
    vaddpd %xmm6, %xmm5, %xmm5
    vsubpd %xmm9, %xmm7, %xmm7
    vaddpd %xmm8, %xmm7, %xmm7
    vaddpd %xmm5, %xmm3, %xmm10
    vaddpd %xmm7, %xmm10, %xmm10
    vmulpd %xmm1, %xmm10, %xmm10
    vaddpd %xmm2, %xmm10, %xmm10
    vmovupd %xmm10, (%rax)
    add $16, %rsi
    add $16, %rax

.Lkone:
    test $1, %cl
    jz .Lkdone
.Lkscalar:                       # exactly 1 element left: scalar kernel
    vmovsd (%rsi), %xmm2
    vmovsd 8(%rsi), %xmm3
    vmovsd -8(%rsi), %xmm4
    vmovsd (%rsi,%r14), %xmm5
    vmovsd (%rsi,%rdx), %xmm6
    vmovsd (%rsi,%r13), %xmm7
    vmovsd (%rsi,%rbp), %xmm8
    vaddsd %xmm2, %xmm2, %xmm9
    vsubsd %xmm9, %xmm3, %xmm3
    vaddsd %xmm4, %xmm3, %xmm3
    vsubsd %xmm9, %xmm5, %xmm5
    vaddsd %xmm6, %xmm5, %xmm5
    vsubsd %xmm9, %xmm7, %xmm7
    vaddsd %xmm8, %xmm7, %xmm7
    vaddsd %xmm5, %xmm3, %xmm10
    vaddsd %xmm7, %xmm10, %xmm10
    vmulsd %xmm1, %xmm10, %xmm10
    vaddsd %xmm2, %xmm10, %xmm10
    vmovsd %xmm10, (%rax)
    add $8, %rsi
    add $8, %rax

.Lkdone:
    add %r14, %r10               # advance src j-level pointer: next j
    add %r14, %r11               # advance dst j-level pointer: next j
    dec %r9
    jnz .Lj

    # after the j loop r10/r11 sit at (i, n-1, 1); rewind the (n-2)
    # j-steps and take one i-step so they point at (i+1, 1, 1)
    mov %r15, %rsi
    imul %r14, %rsi              # (n-2) * jstep
    sub %rsi, %r10
    sub %rsi, %r11
    add %r13, %r10               # src i-level pointer: next i
    add %r13, %r11               # dst i-level pointer: next i
    dec %r8
    jnz .Li

    # bases rbx/r12 were never advanced during the sweep, so they are
    # still at (1,1,1) of their arrays; nothing to rewind here
    dec %rdi
    jnz .Lsweep

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 32
.Lc2:
    .double 2.0, 2.0, 2.0, 2.0
.Lc125:
    .double 0.125, 0.125, 0.125, 0.125
