# ---------------------------------------------------------------------------
#  void scal(long n, double a, double *x)
#
#  System V AMD64 ABI:
#        n  -> %rdi   (long)
#        a  -> %xmm0  (double)
#        x  -> %rdx   (double *)
#
#  Computes in place:   x[i] = a * x[i]   for i = 0 .. n-1
#
#  A 256-bit AVX2 path is used when CPUID reports AVX2 and the OS saves
#  YMM state; otherwise a 128-bit SSE2 path is used.  No external calls.
# ---------------------------------------------------------------------------

        .text
        .globl  scal
        .type   scal, @function
        .p2align 5
scal:
        testq   %rdi, %rdi
        jle     .Lreturn

        # ---- feature probe -----------------------------------------------
        # %rbx is callee saved but CPUID destroys it; x lives in %rdx which
        # CPUID destroys as well -> keep it in %r11.
        pushq   %rbx
        movq    %rdx, %r11

        # CPUID(1): need OSXSAVE (bit 27) and AVX (bit 28)
        movl    $1, %eax
        xorl    %ecx, %ecx
        cpuid
        movl    %ecx, %edx
        andl    $0x18000000, %edx
        cmpl    $0x18000000, %edx
        jne     .Lsse2_entry

        # XGETBV(0): OS must enable XMM (bit 1) and YMM (bit 2) state
        xorl    %ecx, %ecx
        xgetbv
        andl    $0x6, %eax
        cmpl    $0x6, %eax
        jne     .Lsse2_entry

        # CPUID(7,0): need AVX2 (ebx bit 5)
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx
        jz      .Lsse2_entry

        popq    %rbx
        jmp     .Lavx2

.Lsse2_entry:
        popq    %rbx

        # ================= SSE2 path (always available) =================
        movq    %r11, %rax              # x
        movq    %rdi, %rcx              # n
        movapd  %xmm0, %xmm3
        unpcklpd %xmm3, %xmm3           # xmm3 = [a, a]

        .p2align 4
.Lsse2_8:
        cmpq    $8, %rcx
        jb      .Lsse2_2
.Lsse2_8_loop:
        movupd  0(%rax), %xmm0
        movupd  16(%rax), %xmm1
        movupd  32(%rax), %xmm2
        movupd  48(%rax), %xmm4
        mulpd   %xmm3, %xmm0
        mulpd   %xmm3, %xmm1
        mulpd   %xmm3, %xmm2
        mulpd   %xmm3, %xmm4
        movupd  %xmm0, 0(%rax)
        movupd  %xmm1, 16(%rax)
        movupd  %xmm2, 32(%rax)
        movupd  %xmm4, 48(%rax)
        addq    $64, %rax
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     .Lsse2_8_loop

.Lsse2_2:
        cmpq    $2, %rcx
        jb      .Lsse2_1
        movupd  (%rax), %xmm0
        mulpd   %xmm3, %xmm0
        movupd  %xmm0, (%rax)
        addq    $16, %rax
        subq    $2, %rcx
        jmp     .Lsse2_2

.Lsse2_1:
        testq   %rcx, %rcx
        jz      .Lreturn
        movsd   (%rax), %xmm0
        mulsd   %xmm3, %xmm0
        movsd   %xmm0, (%rax)
        jmp     .Lreturn

        # ================= AVX2 path =================
        .p2align 4
.Lavx2:
        movq    %r11, %rax              # x
        movq    %rdi, %rcx              # n
        vbroadcastsd %xmm0, %ymm3       # ymm3 = [a, a, a, a]

        cmpq    $16, %rcx
        jb      .Lavx2_4

        .p2align 4
.Lavx2_16_loop:
        prefetcht0 512(%rax)
        vmovupd  0(%rax), %ymm0
        vmovupd 32(%rax), %ymm1
        vmovupd 64(%rax), %ymm4
        vmovupd 96(%rax), %ymm5
        vmulpd  %ymm3, %ymm0, %ymm0
        vmulpd  %ymm3, %ymm1, %ymm1
        vmulpd  %ymm3, %ymm4, %ymm4
        vmulpd  %ymm3, %ymm5, %ymm5
        vmovupd %ymm0,  0(%rax)
        vmovupd %ymm1, 32(%rax)
        vmovupd %ymm4, 64(%rax)
        vmovupd %ymm5, 96(%rax)
        addq    $128, %rax
        subq    $16, %rcx
        cmpq    $16, %rcx
        jae     .Lavx2_16_loop

.Lavx2_4:
        cmpq    $4, %rcx
        jb      .Lavx2_1
.Lavx2_4_loop:
        vmovupd (%rax), %ymm0
        vmulpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lavx2_4_loop

.Lavx2_1:
        testq   %rcx, %rcx
        jz      .Lavx2_done
.Lavx2_1_loop:
        vmovsd  (%rax), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        decq    %rcx
        jnz     .Lavx2_1_loop

.Lavx2_done:
        vzeroupper
        # fall through

.Lreturn:
        ret

        .size   scal, .-scal
        .section        .note.GNU-stack,"",@progbits
