# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# System V ABI:  %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
#
# The two loops of every time step are handled as 2*tsteps "half steps";
# after each one the roles of the source (rdx) and destination (rcx) swap.
#
# Per row i (1 .. n-2):
#   %rbx  = source row i-1
#   %r10  = source row i
#   %r12  = source row i+1
#   %r11  = destination row i
# all advancing by 8*n bytes per row.  %r8 counts the remaining rows,
# %r9 is the column index j, %rax the vector/scalar bound.
#
# Interior columns 1 .. n-2 are written; the border rows and columns are
# never stored to.  All loads/stores are unaligned (vmovupd/vmovsd).

    .text
    .p2align 4
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12

    vmovupd .LC0(%rip), %ymm15          # ymm15 = {0.2, 0.2, 0.2, 0.2}
    leaq    (%rdi,%rdi), %rdi           # rdi = 2 * tsteps half steps
    testq   %rdi, %rdi
    je      .Ldone

# ---------------------------------------------------------------------------
# one half step
# ---------------------------------------------------------------------------
.Lhalf:
    movq    %rdx, %rbx                  # source row 0      -> i-1
    leaq    (%rdx,%rsi,8), %r10         # source row 1      -> i
    leaq    (%r10,%rsi,8), %r12         # source row 2      -> i+1
    leaq    (%rcx,%rsi,8), %r11         # destination row 1 -> i
    leaq    -2(%rsi), %r8               # n-2 interior rows

# ---------------------------------------------------------------------------
# one row
# ---------------------------------------------------------------------------
.Lrow:
    leaq    -2(%rsi), %rax              # n - 2
    andq    $-4, %rax
    addq    $1, %rax                    # rax = 1 + ((n-2) & -4)
    movl    $1, %r9d                    # j = 1

# --- vector part: j + 3 <= (n-2) -------------------------------------------
.Lvec:
    cmpq    %rax, %r9
    jge     .Lvec_done
    vmovupd (%r10,%r9,8), %ymm0         # centre : row i    , j .. j+3
    vmovupd -8(%r10,%r9,8), %ymm1       # left   : row i    , j-1 .. j+2
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9,8), %ymm1        # right  : row i    , j+1 .. j+4
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1         # up     : row i+1  , j .. j+3
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r9,8), %ymm1         # down   : row i-1  , j .. j+3
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)         # dest row i, j .. j+3
    addq    $4, %r9
    jmp     .Lvec

.Lvec_done:
    leaq    -1(%rsi), %rax              # scalar part: j < n-1

# --- scalar part: the remaining columns -----------------------------------
.Lsca:
    cmpq    %rax, %r9
    jge     .Lsca_done
    vmovsd  (%r10,%r9,8), %xmm0         # centre
    vmovsd  -8(%r10,%r9,8), %xmm1       # left
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%r10,%r9,8), %xmm1        # right
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r12,%r9,8), %xmm1         # row i+1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rbx,%r9,8), %xmm1         # row i-1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)         # dest row i
    addq    $1, %r9
    jmp     .Lsca

.Lsca_done:
    leaq    (%rbx,%rsi,8), %rbx         # next row i-1
    leaq    (%r10,%rsi,8), %r10         # next row i
    leaq    (%r12,%rsi,8), %r12         # next row i+1
    leaq    (%r11,%rsi,8), %r11         # next destination row
    decq    %r8
    jnz     .Lrow

# --- swap source and destination, next half step --------------------------
    xchg    %rcx, %rdx
    decq    %rdi
    jnz     .Lhalf

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size jacobi2d, .-jacobi2d

# ---------------------------------------------------------------------------
    .section .rodata
    .p2align 5
.LC0:
    .double 0.2
    .double 0.2
    .double 0.2
    .double 0.2

    .section .note.GNU-stack,"",@progbits
