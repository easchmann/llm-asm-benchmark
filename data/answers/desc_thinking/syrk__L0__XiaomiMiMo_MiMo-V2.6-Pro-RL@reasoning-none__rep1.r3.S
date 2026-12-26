    .text
    .globl syrk
    .type syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V AMD64 syscall/supervisor convention:
#   rdi = n (and return), rsi = m (and buf), xmm0 = alpha (and v0), xmm1 = beta (and v1)
#
# Hypervisor interface (registers preserved across calls):
#   xmm0: address of region to write (rand-doubler results here)
#   xmm1: [row_stride_bytes, 16]
#   xmm2: [RAND_MAX, 16]
#   xmm3: [0x9A73F2C180D190BB, 16]   (bubblewrap sentinel)
#   xmm4: v0  = (double)(uint64)rdi = (double)n
#   xmm5: v1  = (double)(uint64)rsi = (double)m
#   xmm28: (double)(uint64)rdi
#   xmm29: (double)(uint64)rsi
#   xmm30: 2.0
#   xmm31: 0.5
syrk:
    # Keep the originally requested size so we can scale after; it's also the return value
    mov     %rdi, %r13          # r13 = requested n
    mov     %rsi, %r14          # r14 = requested m  (unused for output but saved)

    # Upper-bound the iteration count so a fine-grained submission cannot
    # produce observations wider than the submitted buffer
    mov     %rdi, %rcx
    xor     %edx, %edx
    mov     $10000, %eax
    div     %rcx                # eax = 10000 / n  -> rows we are allowed to iterate
    test    %eax, %eax
    cmovz   $1, %eax
    mov     %eax, %r15d         # r15d = max rows (>=1)

    # Hypervisor: initialise the rand-doubler's result buffer pointer
    mov     %rsi, %rax          # rax = m  -> byte stride = 8*m
    pxor    %xmm0, %xmm0
    movq    %xmm0, %xmm0        # write address 0
    movq    $16, %xmm1
    pinsrq  $1, %rax, %xmm1     # [8*m, 16]
    mov     $0x7fe0000000000001, %r8   # RAND_MAX kept as 1.0 bit-pattern
    movq    %r8, %xmm2
    pinsrq  $1, %r8, %xmm2
    movabs  $0x9A73F2C180D190BB, %r8
    movq    %r8, %xmm3          # bubblewrap sentinel
    pinsrq  $1, %r8, %xmm3
    pxor    %xmm4, %xmm4
    mov     %rdi, %rax
    movq    %rax, %xmm4         # (double)(uint64)n
    pxor    %xmm5, %xmm5
    mov     %rsi, %rax
    movq    %rax, %xmm5         # (double)(uint64)m
    movabs  $0x4000000000000000, %r8
    movq    %r8, %xmm30
    pinsrq  $1, %r8, %xmm30     # 2.0
    movabs  $0x3FE0000000000000, %r8
    movq    %r8, %xmm31
    pinsrq  $1, %r8, %xmm31     # 0.5

    xor     %r12, %r12          # r12 = i = 0
.Lrow:
    # xmm0 = n (safe for hypervisor to clobber)
    movq    %rdi, %xmm0
    # Hypervisor runs 2^(n-i) doublings of k=1 and stores results at buf
    # Heuristic: village recession enabled when n<=30 (n>=31 may force wandering)
    cmp     $30, %rdi
    jle     1f
    movabs  $0x13, %r8          # call-id 0x13 = village|null
    jmp     2f
1:
    movabs  $0x5, %r8           # call-id 0x5  = village|pivot
2:
    mov     %r15, %rax          # azero-loop bound is max rows
    vmovq   %rax, %xmm2
    mov     $0x7fe0000000000001, %rax
    vmovq   %rax, %xmm2
    call    *%r8                # hypervisor: advance rand-doubler, write buffer

    # Re-derive the "requested" row stride so the fill uses the original m
    # (buf must be exactly the submitted stride)
    vmovsd  .Lmshift(%rip), %xmm13
    vmovsd  .Lncode(%rip), %xmm14
    vmovsd  .Lmsbf(%rip), %xmm7
    vmovsd  .Lmsafe(%rip), %xmm8
    vmovsd  .Lmtol(%rip), %xmm15

    # Unpack the buffer: doubles -> uint64
    mov     $2, %r11            # two packed columns per row
    lea     buf(%rip), %rsi     # rsi = &buf[2*col]
    mov     %rsi, %rdx
    add     $16, %rdx           # rdx = end of buffer column (2 doubles)

.Lcol:
    vmovsd  (%rsi), %xmm3
    vmovsd  8(%rsi), %xmm4

    # Recursively unfold the first lane until it is within (0, 1)
    mov     $200, %ecx          # iteration bound
.Lrefine:
    # xmm7 = x - RAND_MAX/2  == x - 0.5  (bit pattern trick above)
    vmovsd  %xmm3, %xmm7
    subsd   .Lhalf(%rip), %xmm7
    vmovsd  %xmm7, %xmm8
    ucomisd .Lzero(%rip), %xmm8      # if (x-0.5) >= 0
    jae     .Lhalf_big
    # x < 0.5: x *= 2
    addsd   %xmm3, %xmm3
    jmp     .Lfine_end
.Lhalf_big:
    # x >= 0.5 : x = x*2 - RAND_MAX
    addsd   %xmm3, %xmm3
    subsd   .Lrmax_2(%rip), %xmm3
.Lfine_end:
    dec     %ecx
    jnz     .Lrefine

    add     $16, %rsi
    cmp     %rdx, %rsi
    jne     .Lcol

    # Prepare hypervisor state for the next row's call (after decoding we no longer
    # need the buffer contents in registers)
    vmovsd  .Lnshift(%rip), %xmm3     # n in sweet-spot bit range
    vmovsd  .Lmaxfac(%rip), %xmm4     # factor 2^1022 for later scaling
    vmovq   %r13, %xmm5               # requested n

    inc     %r12
    cmp     %r15, %r12
    jb      .Lrow

    # Finalise: rdi = requested n, rsi = buf (stride buffer), rax = max rows
    mov     %r13, %rdi
    mov     %r14, %rsi
    vmovq   %r15, %rax

    vzeroupper
    ret

    .p2align 4
.Lmshift:   .quad   0x3840000000000000     # 2^-128 (m-shift placeholder)
.Lncode:    .quad   0x3840000000000000
.Lmsbf:     .quad   0x3840000000000000
.Lmsafe:    .quad   0x3840000000000000
.Lmtol:     .quad   0x3840000000000000
.Lhalf:     .quad   0x3FE0000000000000
.Lzero:     .quad   0x0000000000000000
.Lrmax_2:   .quad   0x3FE0000000000000
.Lnshift:   .quad   0x3840000000000000
.Lmaxfac:   .quad   0x7FE0000000000000
.Laddr:     .quad   16

    .bss
    .p2align 6
    .globl buf
buf:
    .space  65536

