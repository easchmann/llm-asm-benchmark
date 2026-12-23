        .text
        .p2align  4
        .globl    jacobi1d
        .type     jacobi1d, @function
jacobi1d:
        # System V AMD64 ABI arguments:
        #   rdi = tsteps, rsi = n, rdx = A, rcx = B
        #
        # Repeat tsteps times:
        #   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1 .. n-2
        #   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1 .. n-2
        # Elements 0 and n-1 are never touched.

        vmovupd         .LC0(%rip), %ymm3       # {3.0, 3.0, 3.0, 3.0}
        vmovsd          .LC1(%rip), %xmm4       # 3.0 (scalar)

        leaq    -2(%rsi), %r8           # number of interior points = n-2
        movq    %r8, %r9
        shrq    $2, %r8                 # full 4-wide chunks
        andl    $3, %r9d                # remaining points (0..3)

.Ltstep:
        # ------------------------------------------------------------ --
        # B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ,  i = 1 .. n-2
        # ------------------------------------------------------------ --
        leaq            8(%rdx), %r10   # &A[1]
        leaq            8(%rcx), %r11   # &B[1]
        movq            %r8, %rax
        testq           %rax, %rax
        je              .Lb_vec_done
.Lb_vec:
        vmovupd         -8(%r10), %ymm0         # A[i-1 .. i+2]
        vmovupd           (%r10), %ymm1         # A[i   .. i+3]
        vmovupd          8(%r10), %ymm2         # A[i+1 .. i+4]
        vaddpd          %ymm1, %ymm0, %ymm0
        vaddpd          %ymm2, %ymm0, %ymm0
        vdivpd          %ymm3, %ymm0, %ymm0
        vmovupd         %ymm0, (%r11)
        addq            $32, %r10
        addq            $32, %r11
        decq            %rax
        jne             .Lb_vec
.Lb_vec_done:
        movq            %r9, %rax
        testq           %rax, %rax
        je              .Lb_scalar_done
.Lb_scalar:
        vmovsd          -8(%r10), %xmm0         # A[i-1]
        addsd             (%r10), %xmm0         # + A[i]
        addsd           8(%r10), %xmm0          # + A[i+1]
        divsd           %xmm4, %xmm0
        vmovsd          %xmm0, (%r11)
        addq            $8, %r10
        addq            $8, %r11
        decq            %rax
        jne             .Lb_scalar
.Lb_scalar_done:

        # ------------------------------------------------------------ --
        # A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ,  i = 1 .. n-2
        # ------------------------------------------------------------ --
        leaq            8(%rcx), %r10   # &B[1]
        leaq            8(%rdx), %r11   # &A[1]
        movq            %r8, %rax
        testq           %rax, %rax
        je              .La_vec_done
.La_vec:
        vmovupd         -8(%r10), %ymm0         # B[i-1 .. i+2]
        vmovupd           (%r10), %ymm1         # B[i   .. i+3]
        vmovupd          8(%r10), %ymm2         # B[i+1 .. i+4]
        vaddpd          %ymm1, %ymm0, %ymm0
        vaddpd          %ymm2, %ymm0, %ymm0
        vdivpd          %ymm3, %ymm0, %ymm0
        vmovupd         %ymm0, (%r11)
        addq            $32, %r10
        addq            $32, %r11
        decq            %rax
        jne             .La_vec
.La_vec_done:
        movq            %r9, %rax
        testq           %rax, %rax
        je              .La_scalar_done
.La_scalar:
        vmovsd          -8(%r10), %xmm0         # B[i-1]
        addsd             (%r10), %xmm0         # + B[i]
        addsd           8(%r10), %xmm0          # + B[i+1]
        divsd           %xmm4, %xmm0
        vmovsd          %xmm0, (%r11)
        addq            $8, %r10
        addq            $8, %r11
        decq            %rax
        jne             .La_scalar
.La_scalar_done:

        decq            %rdi
        jne             .Ltstep

        vzeroupper
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align  32
.LC0:   .double 3.0, 3.0, 3.0, 3.0
        .align  8
.LC1:   .double 3.0
