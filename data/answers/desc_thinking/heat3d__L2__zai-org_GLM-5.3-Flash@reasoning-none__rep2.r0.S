# ---------------------------------------------------------------------------
# void heat3d(long tsteps, long n, double *A, double *B)
#
#   for each of tsteps time steps:
#       for all interior 1 <= i,j,k <= n-2:
#           B[i][j][k] = A[i][j][k]
#              + 0.125 * ((A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
#                       + (A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
#                       + (A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1]))
#       ... and the identical update from B back into A.
#   Boundary elements of both arrays are never written.
#
# x86-64 System V ABI, GNU assembler (AT&T syntax).  Vectorized along the
# fastest index k: AVX (256-bit) when detected at run time, otherwise
# baseline SSE2.  No AVX-512, no external calls.
# ---------------------------------------------------------------------------
        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $32, %rsp                   # local loop counters

        mov     %rdx, %r12                  # r12 = A
        mov     %rcx, %r13                  # r13 = B

# ---- run-time AVX check: CPUID(1).ECX.AVX/OSXSAVE then xgetbv (XCR0) ------
        xor     %r14d, %r14d                # 0 -> SSE2 path
        mov     $1, %eax
        cpuid
        and     $0x18000000, %ecx           # OSXSAVE(bit27) | AVX(bit28)
        cmp     $0x18000000, %ecx
        jne     .Lnoavx
        xor     %ecx, %ecx
        xgetbv                              # edx:eax = XCR0
        and     $0x6, %eax                  # XMM|YMM state enabled?
        cmp     $0x6, %eax
        jne     .Lnoavx
        mov     $1, %r14d                   # 1 -> AVX path
.Lnoavx:

# ---- strides: rbx = n, rbp = plane bytes (n*n*8), r15 = row bytes (n*8) ---
        mov     %rsi, %rbx
        mov     %rbx, %rax
        imul    %rbx, %rax
        shl     $3, %rax
        mov     %rax, %rbp
        mov     %rbx, %r15
        shl     $3, %r15

        mov     %rdi, 24(%rsp)              # tsteps counter
        test    %rdi, %rdi
        jz      .Ldone

.Ltime:
        movq    $2, 16(%rsp)                # two half-sweeps per time step
.Lsweep:
        mov     %rbx, %rax
        sub     $2, %rax
        mov     %rax, (%rsp)                # i counter = n-2
.Li:
        mov     %rbx, %rax
        sub     $2, %rax
        mov     %rax, 8(%rsp)               # j counter = n-2
.Lj:
# ---- row start offset in bytes: (i*n + j)*n*8 = i*plane + j*row ----------
        mov     8(%rsp), %rax
        lea     -1(%rbx), %rdx
        sub     %rax, %rdx                  # j = n-1 - countdown
        imul    %r15, %rdx
        mov     (%rsp), %rax
        lea     -1(%rbx), %rcx
        sub     %rax, %rcx                  # i = n-1 - countdown
        imul    %rbp, %rcx
        add     %rdx, %rcx                  # row byte offset

# ---- pointers to element k=1 of every row involved ------------------------
        lea     8(%r12,%rcx), %r8           # center: src[i][j][1]
        lea     8(%r13,%rcx), %rdi          # dst   : dst[i][j][1]
        lea     (%r8,%rbp), %r9             # i+1 plane
        mov     %r8, %r10
        sub     %rbp, %r10                  # i-1 plane
        lea     (%r8,%r15), %r11            # j+1 row
        mov     %r8, %rsi
        sub     %r15, %rsi                  # j-1 row

# ---- inner (k) loop trip counts -------------------------------------------
        mov     %rbx, %rcx
        sub     $2, %rcx                    # m = n-2 interior points
        mov     %rcx, %rdx                  # tail = m % vector width
        test    %r14, %r14
        jnz     .LrowAVX

# ================= SSE2 kernel: 2 doubles per vector =======================
        shr     $1, %rcx
        and     $1, %rdx
        test    %rcx, %rcx
        jz      .Ltail
        .p2align 4
.LvS:
        movupd  (%r8), %xmm4                # c
        movupd  8(%r8), %xmm5               # k+1..
        movupd  -8(%r8), %xmm6              # k-1..
        movupd  (%r9), %xmm0                # i+1 plane
        movupd  (%r10), %xmm1               # i-1 plane
        movupd  (%r11), %xmm2               # j+1 row
        movupd  (%rsi), %xmm3               # j-1 row
        movapd  %xmm4, %xmm7
        addpd   %xmm4, %xmm7                # 2c (exact)
        subpd   %xmm7, %xmm5
        addpd   %xmm6, %xmm5                # Dk
        subpd   %xmm7, %xmm0
        addpd   %xmm1, %xmm0                # Di
        subpd   %xmm7, %xmm2
        addpd   %xmm3, %xmm2                # Dj
        addpd   %xmm0, %xmm2                # Di + Dj
        addpd   %xmm5, %xmm2                # + Dk
        mulpd   .Linv8(%rip), %xmm2         # * 0.125
        addpd   %xmm4, %xmm2                # + c
        movupd  %xmm2, (%rdi)
        add     $16, %r8
        add     $16, %r9
        add     $16, %r10
        add     $16, %r11
        add     $16, %rsi
        add     $16, %rdi
        dec     %rcx
        jnz     .LvS

.Ltail:
        test    %rdx, %rdx
        jz      .Lrowdone
        .p2align 4
.Lt:
        movsd   (%r8), %xmm4                # c
        movsd   8(%r8), %xmm5               # k+1
        movapd  %xmm4, %xmm7
        addsd   %xmm4, %xmm7                # 2c
        subsd   %xmm7, %xmm5
        addsd   -8(%r8), %xmm5              # Dk
        movsd   (%r9), %xmm0
        subsd   %xmm7, %xmm0
        addsd   (%r10), %xmm0               # Di
        movsd   (%r11), %xmm2
        subsd   %xmm7, %xmm2
        addsd   (%rsi), %xmm2               # Dj
        addsd   %xmm0, %xmm2
        addsd   %xmm5, %xmm2
        mulsd   .Linv8(%rip), %xmm2
        addsd   %xmm4, %xmm2
        movsd   %xmm2, (%rdi)
        add     $8, %r8
        add     $8, %r9
        add     $8, %r10
        add     $8, %r11
        add     $8, %rsi
        add     $8, %rdi
        dec     %rdx
        jnz     .Lt

.Lrowdone:
        decq    8(%rsp)
        jnz     .Lj
        decq    (%rsp)
        jnz     .Li
        xchg    %r12, %r13                  # swap src/dst for 2nd half-step
        decq    16(%rsp)
        jnz     .Lsweep
        decq    24(%rsp)
        jnz     .Ltime

        test    %r14d, %r14d
        jz      .Lnovz
        vzeroupper
.Lnovz:
.Ldone:
        add     $32, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

# ================= AVX kernel: 4 doubles per vector ========================
        .p2align 4
.LrowAVX:
        shr     $2, %rcx
        and     $3, %rdx
        test    %rcx, %rcx
        jz      .Ltail
.LvA:
        vmovupd (%r8), %ymm4                # c
        vmovupd 8(%r8), %ymm5               # k+1..
        vmovupd -8(%r8), %ymm6              # k-1..
        vmovupd (%r9), %ymm0                # i+1 plane
        vmovupd (%r10), %ymm1               # i-1 plane
        vmovupd (%r11), %ymm2               # j+1 row
        vmovupd (%rsi), %ymm3               # j-1 row
        vaddpd  %ymm4, %ymm4, %ymm7         # 2c (exact)
        vsubpd  %ymm7, %ymm5, %ymm5
        vaddpd  %ymm6, %ymm5, %ymm5         # Dk
        vsubpd  %ymm7, %ymm0, %ymm0
        vaddpd  %ymm1, %ymm0, %ymm0         # Di
        vsubpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm3, %ymm2, %ymm2         # Dj
        vaddpd  %ymm0, %ymm2, %ymm2         # Di + Dj
        vaddpd  %ymm5, %ymm2, %ymm2         # + Dk
        vmulpd  .Linv8(%rip), %ymm2, %ymm2  # * 0.125
        vaddpd  %ymm4, %ymm2, %ymm2         # + c
        vmovupd %ymm2, (%rdi)
        add     $32, %r8
        add     $32, %r9
        add     $32, %r10
        add     $32, %r11
        add     $32, %rsi
        add     $32, %rdi
        dec     %rcx
        jnz     .LvA
        jmp     .Ltail

        .size   heat3d, .-heat3d

# 0.125 == 1/8 is exactly representable; 8 identical doubles for the
# 256-bit multiply, the leading bytes serve the 128-bit / scalar paths.
        .section .rodata
        .p2align 5
.Linv8:
        .double 0.125, 0.125, 0.125, 0.125
        .double 0.125, 0.125, 0.125, 0.125

        .section .note.GNU-stack,"",@progbits
