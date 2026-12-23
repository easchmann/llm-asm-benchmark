# jacobi1d.S -- x86-64, GNU as, AT&T syntax, System V ABI
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each timestep:
#   pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1..n-2
#   pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1..n-2
# A and B do not overlap. Leaf function; only caller-saved registers used.
#
# Register use:
#   rdi    outer timestep counter (counts down)
#   rdx    pass counter (2 -> 0), reloaded each timestep
#   r8     current source base (A on pass 1, B on pass 2)
#   r9     current destination base
#   r10    n - 5  = last allowed 4-wide vector start index
#   r11    n - 2  = last interior index (tail bound, inclusive)
#   rax    element index i (starts at 1)
#   ymm4   broadcast constant 3.0 (divisor)
#   ymm0-2 shifted loads left / center / right
#
# Encoding note: element stride is 8 bytes, so [base + index*8 + {-8,0,8}]
# covers all loads/stores with disp8; same index bounds serve both arrays
# across the xchg swap.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    testq   %rdi, %rdi
    jle     .Lreturn                    # tsteps <= 0: no-op

    movq    %rdx, %r8                   # r8 = src = A
    movq    %rcx, %r9                   # r9 = dst = B
    leaq    -5(%rsi), %r10              # r10 = n - 5
    leaq    -2(%rsi), %r11              # r11 = n - 2
    vbroadcastsd .LC3(%rip), %ymm4      # ymm4 = {3.0, 3.0, 3.0, 3.0}

.Ltstep:
    movl    $2, %edx                    # two stencil passes per timestep

.Lpass:
    movl    $1, %eax                    # i = 1 (zero-extended)
    cmpq    %r10, %rax
    jg      .Ltail_entry                # n < 6: no full vector possible

.Lvector:                               # dst[i..i+3] = (src[i-1]+src[i]+src[i+1] ...)/3
    vmovupd -8(%r8,%rax,8), %ymm0       # left:   src[i-1 .. i+2]
    vmovupd  (%r8,%rax,8), %ymm1        # center: src[i   .. i+3]
    vmovupd 8(%r8,%rax,8), %ymm2        # right:  src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0         # (left + center)
    vaddpd  %ymm2, %ymm0, %ymm0         #  + right, matching C order
    vdivpd  %ymm4, %ymm0, %ymm0         # / 3.0
    vmovupd %ymm0, (%r9,%rax,8)         # dst[i .. i+3]; i+3 <= n-2
    addq    $4, %rax
    cmpq    %r10, %rax
    jle     .Lvector

.Ltail_entry:
    cmpq    %r11, %rax
    jg      .Lpass_done                 # 0..3 leftover elements

.Ltail:                                 # scalar remainder, one element at a time
    vmovsd  -8(%r8,%rax,8), %xmm0       # src[i-1]
    vmovsd  (%r8,%rax,8), %xmm1         # src[i]
    vmovsd  8(%r8,%rax,8), %xmm2        # src[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)         # dst[i]; i <= n-2
    addq    $1, %rax
    cmpq    %r11, %rax
    jle     .Ltail

.Lpass_done:
    xchgq   %r8, %r9                    # swap src/dst: pass 2 computes A from B
    subq    $1, %rdx
    jne     .Lpass

    subq    $1, %rdi                    # next timestep; roles restored to A,B
    jne     .Ltstep

.Lreturn:
    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .balign 8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
