# void scal(long n, double a, double *x)
# System V AMD64: n -> rdi, a -> xmm0, x -> rdx
# Computes x[i] = a * x[i] for i in [0, n)

    .text
    .globl  scal
    .type   scal, @function
scal:
    # Broadcast a into all lanes of xmm0 (need xmm0 = [a,a])
    vmovddup    %xmm0, %xmm0                # xmm0 = [ a, a ]

    movq        %rdi, %rax                  # rax = remaining element count

.Lloop8:
    cmpl        $8, %edi
    jb          .Lloop4
    # Process 8 doubles with a full YMM register
    vmulpd      (%rdx), %ymm0, %ymm1        # multiply 8 doubles
    vmovupd     %ymm1, (%rdx)               # store back (unaligned is fine)
    addq        $32, %rdx
    subl        $8, %edi
    jmp         .Lloop8

.Lloop4:
    cmpl        $4, %edi
    jb          .Ltail
    # Process 4 doubles with an XMM register
    vmulpd      (%rdx), %xmm0, %xmm1        # multiply 4 doubles
    vmovupd     %xmm1, (%rdx)
    addq        $16, %rdx
    subl        $4, %edi

.Ltail:
    testl       %edi, %edi
    je          .Ldone
    # Scalar tail: handle remaining 1..3 elements
.Ltail_loop:
    vmulsd      (%rdx), %xmm0, %xmm1        # multiply one double (low lane)
    vmovsd      %xmm1, (%rdx)
    addq        $8, %rdx
    decl        %edi
    jne         .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
