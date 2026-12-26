# call-id: 062085
#-----------------------------------------------------------------------------
# jacobi2d.S -- 2-D five-point Jacobi relaxation stencil (double precision)
#
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# System V AMD64 ABI: rdi = tsteps, rsi = n, rdx = A, rcx = B.
#
# Per time step (interior 1 <= i,j <= n-2 only; borders untouched):
#   B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
#   A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
#
# The inner loop is vectorised with AVX (4 doubles per ymm); a scalar tail
# handles the leftover (n-2) % 4 columns.  The additions are performed in
# exactly the order of the C expression, so results are bit-identical to
# the scalar C code.
#-----------------------------------------------------------------------------

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

#--- one full stencil sweep --------------------------------------------------
# macro stencil_pass SRC, DST, TAG
#     DST[i][j] = 0.2*(SRC[i][j] + SRC[i][j-1] + SRC[i][j+1]
#                      + SRC[i+1][j] + SRC[i-1][j])   for all interior (i,j)
#
# Provided by the caller (kept in callee-saved registers):
#       r13 = n,  r15 = 8*n (row stride in bytes),  ymm15 = 0.2
#       (low 64 bits of ymm15 are used by the scalar tail as well)
# Clobbers: rax, rcx, rdx, r8-r11, xmm0-xmm5 (ymm0-ymm4).
#---
        .macro  stencil_pass SRC, DST, TAG

        mov     %r13, %rcx              # rcx = number of interior rows = n-2
        sub     $2, %rcx
        test    %rcx, %rcx
        jz      .Ldone\TAG              # n <= 2 : no interior elements
        mov     %rcx, %rdx              # rdx = interior columns per row = n-2

        lea     8(\SRC), %r8            # r8  = SRC[0][1]   (north row)
        lea     8(\SRC,%r15,1), %r9     # r9  = SRC[1][1]   (centre row)
        lea     (%r9,%r15,1), %r10      # r10 = SRC[2][1]   (south row)
        lea     8(\DST,%r15,1), %r11    # r11 = DST[1][1]   (destination row)

.Lrow\TAG:
        mov     %rdx, %rax
        shr     $2, %rax                # number of full 4-lane chunks
        jz      .Ltail\TAG
.Lvec\TAG:
        vmovupd (%r9), %ymm0            # SRC[i][j .. j+3]           centre
        vmovupd -8(%r9), %ymm1          # SRC[i][j-1 .. j+2]         left
        vmovupd 8(%r9), %ymm2           # SRC[i][j+1 .. j+4]         right
        vmovupd (%r10), %ymm3           # SRC[i+1][j .. j+3]         south
        vmovupd (%r8), %ymm4            # SRC[i-1][j .. j+3]         north
        vaddpd  %ymm1, %ymm0, %ymm0     # + left
        vaddpd  %ymm2, %ymm0, %ymm0     # + right
        vaddpd  %ymm3, %ymm0, %ymm0     # + south
        vaddpd  %ymm4, %ymm0, %ymm0     # + north
        vmulpd  %ymm15, %ymm0, %ymm0    # * 0.2
        vmovupd %ymm0, (%r11)
        add     $32, %r8
        add     $32, %r9
        add     $32, %r10
        add     $32, %r11
        dec     %rax
        jnz     .Lvec\TAG
.Ltail\TAG:
        mov     %rdx, %rax
        and     $3, %rax                # 1..3 leftover interior columns
        jz      .Lrowend\TAG
.Lscal\TAG:
        vmovsd  -8(%r9), %xmm1          # left
        vmovsd  (%r9), %xmm2            # centre
        vmovsd  8(%r9), %xmm3           # right
        vmovsd  (%r10), %xmm4           # south
        vmovsd  (%r8), %xmm5            # north
        vaddsd  %xmm1, %xmm2, %xmm0     # centre + left
        vaddsd  %xmm3, %xmm0, %xmm0     # + right
        vaddsd  %xmm4, %xmm0, %xmm0     # + south
        vaddsd  %xmm5, %xmm0, %xmm0     # + north
        vmulsd  %xmm15, %xmm0, %xmm0    # * 0.2
        vmovsd  %xmm0, (%r11)
        add     $8, %r8
        add     $8, %r9
        add     $8, %r10
        add     $8, %r11
        dec     %rax
        jnz     .Lscal\TAG
.Lrowend\TAG:
        # Exactly n-2 interior columns were consumed, so every pointer now
        # sits on element j = n-1 of the row just finished; +16 bytes moves
        # it to element j = 1 of the next row, since 8*(n-2) + 16 == 8*n.
        add     $16, %r8
        add     $16, %r9
        add     $16, %r10
        add     $16, %r11
        dec     %rcx
        jnz     .Lrow\TAG
.Ldone\TAG:
        .endm

        .p2align 4
jacobi2d:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r14              # r14 = remaining time steps
        mov     %rsi, %r13              # r13 = n
        mov     %rdx, %rbx              # rbx = A
        mov     %rcx, %r12              # r12 = B
        mov     %r13, %r15
        shl     $3, %r15                # r15 = row stride in bytes = 8*n

        vbroadcastsd .LC0(%rip), %ymm15   # ymm15 = 0.2 in all four lanes

.Ltimestep:
        stencil_pass %rbx, %r12, 1     # B <- f(A)
        stencil_pass %r12, %rbx, 2     # A <- f(B)
        dec     %r14
        jnz     .Ltimestep

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  32
.LC0:
        .double 0.2
