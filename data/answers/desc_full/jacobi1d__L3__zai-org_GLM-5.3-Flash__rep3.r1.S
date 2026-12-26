# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64, GNU assembler, AT&T syntax.
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Per timestep (two sweeps):
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2
#   (second sweep uses the B values just written; boundaries unchanged)
#
# Each sweep handles the interior with a 4-wide AVX (ymm) vector loop
# using unaligned loads/stores, followed by a scalar cleanup for the
# last (n-2) % 4 elements.  Boundary elements are never written.

    .text
    .globl  jacobi1d
    .p2align 4

    .section .rodata
    .p2align 3
.LC0:
    .double 3.0

    .text
jacobi1d:
    # xmm1 = 3.0 (scalar), ymm3 = 3.0 broadcast (vector)
    vmovsd      .LC0(%rip), %xmm1
    vbroadcastsd .LC0(%rip), %ymm3

    # r8 = 2 * tsteps  (each code-loop iteration is ONE sweep:
    # timestep = sweep(B<-A) + sweep(A<-B); even count restores pointers)
    lea         (%rdi,%rdi), %r8

.Lsweep_loop:
    # --- per-sweep setup -------------------------------------------------
    mov         %rsi, %rax          # rax = n
    sub         $2,  %rax           # rax = m = n - 2 (number of interior elems)
    mov         %rax, %r10
    and         $3,  %r10           # r10 = rem = m & 3  (scalar tail count)
    sub         %r10, %rax          # rax = 4 * nvec     (vector-covered elems)
    lea         1(%rax), %rdi       # rdi = s = 1 + 4*nvec (first scalar index)
    mov         %rax, %r9
    shl         $3,  %r9            # r9 = byte end of vector loop = 32 * nvec

    # --- vector loop: dst[j] = (src[j-1] + src[j] + src[j+1]) / 3 --------
    test        %rax, %rax
    je          .Lscalar
    xor         %r11d, %r11d
.Lvec_loop:
    vmovupd     (%rdx,%r11),     %ymm0      # src[i-1 .. i+2]
    vmovupd     8(%rdx,%r11),    %ymm1      # src[i   .. i+3]
    vmovupd     16(%rdx,%r11),   %ymm2      # src[i+1 .. i+4]
    vaddpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm2, %ymm0, %ymm0
    vdivpd      %ymm3, %ymm0, %ymm0
    vmovupd     %ymm0, 8(%rcx,%r11)         # dst[i .. i+3]
    add         $32, %r11
    cmp         %r9, %r11
    jb          .Lvec_loop

    # --- scalar cleanup loop (rem elements, indices s .. n-2) ------------
.Lscalar:
    test        %r10, %r10
    je          .Lswap
.Lscl_loop:
    vmovsd      (%rdx,%rdi,8),      %xmm0   # src[i]
    vaddsd      -8(%rdx,%rdi,8),    %xmm0, %xmm0   # += src[i-1]
    vaddsd      8(%rdx,%rdi,8),     %xmm0, %xmm0   # += src[i+1]
    vdivsd      %xmm1, %xmm0, %xmm0         # /= 3.0
    vmovsd      %xmm0, (%rcx,%rdi,8)        # dst[i]
    inc         %rdi
    dec         %r10
    jne         .Lscl_loop

    # --- swap roles: next sweep reads what this sweep wrote --------------
.Lswap:
    xchg        %rdx, %rcx           # swap A and B pointers
    dec         %r8
    jne         .Lsweep_loop

    # after an even number of swaps, rdx = A and rcx = B again
    vzeroupper
    ret
