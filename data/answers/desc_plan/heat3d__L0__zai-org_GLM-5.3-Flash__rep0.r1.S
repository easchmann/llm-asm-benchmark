# heat3d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
# AVX 4-wide vectorization of the unit-stride k loop, with 2-wide (xmm)
# and scalar tails.  Each timestep performs two sweeps (A->B then B->A);
# the sweep body is written once and executed 2*tsteps times, exchanging
# the src/dst base pointers before every sweep.  rbx/r12 are initialized
# swapped (rbx = B, r12 = A) so the first xchg makes sweep 1 go A->B.
#
# Register map (callee-saved saved in prologue):
#   rbx : source i-level base pointer (at (i,1,1) of current i)
#   r12 : destination i-level base pointer
#   r13 : +istep = 8*n*n          (i+1 element at (%r11,%r13))
#   r14 : +jstep = 8*n            (j+1 element at (%r11,%r14))
#   rbp : -istep                  (i-1 element at (%r11,%rbp))
#   r15 : kcount = n-2
# Scratch:
#   rdx : -jstep                  (j-1 element at (%r11,%rdx))
#   rdi : sweep counter (2*tsteps), r8 : i counter, r9 : j counter
#   r10 : src j-level pointer, r11 : src k pointer, rsi : dst k pointer
#   rcx : k counter, rax : scratch (init / per-sweep restore)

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
    inc %rax                     # n*n + n + 1
    shl $3, %rax                 # byte offset of element (1,1,1)
    add %rax, %rdx
    add %rax, %rcx               # rdx -> A(1,1,1), rcx -> B(1,1,1)
    mov %rcx, %rbx               # rbx = B interior pointer (pre-swapped)
    mov %rdx, %r12               # r12 = A interior pointer
    mov %r14, %rdx
    neg %rdx                     # rdx = -jstep
    mov %rsi, %r15
    sub $2, %r15                 # r15 = kcount = n - 2 (>= 1)
    add %rdi, %rdi               # rdi = 2*tsteps sweeps

.Ltime:
    xchg %rbx, %r12              # exchange src/dst roles before every sweep
    vmovapd .Ltwo(%rip), %ymm0   # {2.0 x4}; lower xmm half usable
    vmovapd .Lone8(%rip), %ymm1  # {0.125 x4}; lower xmm half usable

    mov %r15, %r8                # i counter = n - 2, i = 1..n-2
.Li:
    mov %rbx, %r10               # r10 = src j-level pointer (at (i,1,1))
    mov %r15, %r9                # j counter = n - 2, j = 1..n-2
.Lj:
    mov %r10, %r11               # r11 = src k pointer (at (i,j,1))
    mov %r12, %rsi               # rsi = dst k pointer
    mov %r15, %rcx               # k counter = kcount

    cmp $4, %rcx
    jb .Lktail
.Lkv:                            # 4-wide AVX body: k, k+1, k+2, k+3
    vmovupd (%r11), %ymm2        # center c
    vmovupd 8(%r11), %ymm3       # k+1
    vmovupd -8(%r11), %ymm4      # k-1
    vmovupd (%r11,%r14), %ymm5   # j+1   (r11 + jstep)
    vmovupd (%r11,%rdx), %ymm6   # j-1   (r11 - jstep)
    vmovupd (%r11,%r13), %ymm7   # i+1   (r11 + istep)
    vmovupd (%r11,%rbp), %ymm8   # i-1   (r11 - istep)
    vaddpd %ymm2, %ymm2, %ymm9   # two_c = c + c (exact)
    vsubpd %ymm9, %ymm3, %ymm3   # (k+1) - 2c
    vaddpd %ymm4, %ymm3, %ymm3   #          + (k-1)
    vsubpd %ymm9, %ymm5, %ymm5   # (j+1) - 2c
    vaddpd %ymm6, %ymm5, %ymm5   #          + (j-1)
    vsubpd %ymm9, %ymm7, %ymm7   # (i+1) - 2c
    vaddpd %ymm8, %ymm7, %ymm7   #          + (i-1)
    vaddpd %ymm5, %ymm3, %ymm10  # kterm + jterm
    vaddpd %ymm7, %ymm10, %ymm10 # + iterm
    vmulpd %ymm1, %ymm10, %ymm10 # * 0.125 (exact)
    vaddpd %ymm2, %ymm10, %ymm10 # + center
    vmovupd %ymm10, (%rsi)
    add $32, %r11
    add $32, %rsi
    sub $4, %rcx
    cmp $4, %rcx
    jae .Lkv

.Lktail:                         # rcx = kcount mod 4 (0..3) remains
    test $2, %ecx
    jz .Lkscalar
.Lktwo:                          # exactly 2 elements left: 128-bit kernel
    vmovupd (%r11), %xmm2
    vmovupd 8(%r11), %xmm3
    vmovupd -8(%r11), %xmm4
    vmovupd (%r11,%r14), %xmm5
    vmovupd (%r11,%rdx), %xmm6
    vmovupd (%r11,%r13), %xmm7
    vmovupd (%r11,%rbp), %xmm8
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
    vmovupd %xmm10, (%rsi)
    add $16, %r11
    add $16, %rsi

.Lkscalar:
    test $1, %ecx
    jz .Lkdone
.Lkone:                          # exactly 1 element left: scalar kernel
    vmovsd (%r11), %xmm2
    vmovsd 8(%r11), %xmm3
    vmovsd -8(%r11), %xmm4
    vmovsd (%r11,%r14), %xmm5
    vmovsd (%r11,%rdx), %xmm6
    vmovsd (%r11,%r13), %xmm7
    vmovsd (%r11,%rbp), %xmm8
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
    vmovsd %xmm10, (%rsi)
    add $8, %r11
    add $8, %rsi

.Lkdone:
    add %r14, %r10               # advance src j-level pointer: next j
    add %r14, %r12               # advance dst i-level base: next j
    dec %r9
    jnz .Lj

    # both rbx and r12 have been advanced by (n-2)*jstep so far;
    # advance them by one more i-level step relative to that
    mov %r15, %rax
    imul %r14, %rax              # (n-2) * jstep
    sub %rax, %rbx
    sub %rax, %r12               # now rbx/r12 back at (i,1,1) of this i
    add %r13, %rbx               # advance src i-level pointer: next i
    add %r13, %r12               # advance dst i-level pointer: next i
    dec %r8
    jnz .Li

    # restore rbx/r12 to their (1,1,1) positions:
    # they hold (n-1,1,1); rewind (n-2) full i-steps
    mov %r15, %rax
    imul %r13, %rax              # (n-2) * istep
    sub %rax, %rbx
    sub %rax, %r12

    dec %rdi
    jnz .Ltime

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
.Ltwo:
    .double 2.0, 2.0, 2.0, 2.0
.Lone8:
    .double 0.125, 0.125, 0.125, 0.125
