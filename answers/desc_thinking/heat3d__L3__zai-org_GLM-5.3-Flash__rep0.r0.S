# heat3d — 3D 7-point heat stencil (A→B, then B→A), AVX vectorized along k

 assm
# heat3d(long tsteps, long n, double *A, double *B)
#
# Repeats tsteps times:
#   B_int[i][j][k] = A[i][j][k] + 0.125*( (A[i+1]-2A+A[i-1])   (i axis)
#                                       + (A[j+1]-2A+A[j-1])   (j axis)
#                                       + (A[k+1]-2A+A[k-1]) ) (k axis)
#   then the same from B back into A.
# Boundaries of both arrays are never written.
#
# Vectorization: 4 doubles per ymm along the fastest index (k), with a
# scalar tail. The two sweeps per time step share one kernel by swapping
# the src/dst pointers.
#
# Register map (System V args: rdi=tsteps rsi=n rdx=A rcx=B):
#   r8  src pointer, r9  dst pointer (swapped each sweep)
#   r10 n, r11 n*n
#   rax -8*n (byte offset to j-1), r15 -8*n*n (byte offset to i-1)
#   rdi tsteps counter, r13 sweep counter, r12 plane (i) counter
#   rbp src plane base, r14 dst plane base
#   rbx row (j) counter, rsi src row ptr, rcx dst row ptr,
#   rdx chunk/tail counter
#   ymm0 0.125 broadcast; ymm2..ymm9 temporaries (ymm2 = center)
        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rsi, %r10              # r10 = n
        mov     %rsi, %r11
        imul    %rsi, %r11              # r11 = n*n
        mov     %rdx, %r8               # r8 = src = A
        mov     %rcx, %r9               # r9 = dst = B

        mov     %r10, %rax
        neg     %rax
        shl     $3, %rax                # rax = -8n
        mov     %r11, %r15
        neg     %r15
        shl     $3, %r15                # r15 = -8*n*n

        vmovapd .Lc125(%rip), %ymm0     # ymm0 = 0.125 (all lanes)

.Ltime:
        mov     $2, %r13                # two sweeps per time step
.Lpass:
        lea     (%r8,%r11,8), %rbp      # src plane base, i = 1
        lea     (%r9,%r11,8), %r14      # dst plane base, i = 1
        mov     %r10, %r12
        sub     $2, %r12                # number of interior planes
.Liloop:
        lea     8(%rbp,%r10,8), %rsi    # src: row j=1, element k=1
        lea     8(%r14,%r10,8), %rcx    # dst: row j=1, element k=1
        mov     %r10, %rbx
        sub     $2, %rbx                # number of interior rows
.Ljloop:
        mov     %r10, %rdx
        sub     $2, %rdx                # m = n-2 interior elements
        shr     $2, %rdx                # chunks of 4
        test    %rdx, %rdx
        jz      .Ltail
        .p2align 5
.Lvec:
        vmovupd (%rsi), %ymm2          # c        = A[k]
        vmovupd -8(%rsi), %ymm3        # A[k-1]
        vmovupd 8(%rsi), %ymm4         # A[k+1]
        vmovupd (%rsi,%rax), %ymm5     # A[j-1]
        vmovupd (%rsi,%r10,8), %ymm6   # A[j+1]
        vmovupd (%rsi,%r15), %ymm7     # A[i-1]
        vmovupd (%rsi,%r11,8), %ymm8   # A[i+1]
        vaddpd  %ymm2, %ymm2, %ymm9    # 2*c
        vsubpd  %ymm9, %ymm8, %ymm8    # A[i+1] - 2c
        vaddpd  %ymm7, %ymm8, %ymm8    #   + A[i-1]
        vsubpd  %ymm9, %ymm6, %ymm6    # A[j+1] - 2c
        vaddpd  %ymm5, %ymm6, %ymm6    #   + A[j-1]
        vsubpd  %ymm9, %ymm4, %ymm4    # A[k+1] - 2c
        vaddpd  %ymm3, %ymm4, %ymm4    #   + A[k-1]
        vaddpd  %ymm6, %ymm8, %ymm8    # SD_i + SD_j
        vaddpd  %ymm4, %ymm8, %ymm8    #   + SD_k
        vmulpd  %ymm0, %ymm8, %ymm8    # * 0.125
        vaddpd  %ymm8, %ymm2, %ymm2    # c + 0.125*(...)
        vmovupd %ymm2, (%rcx)
        add     $32, %rsi
        add     $32, %rcx
        dec     %rdx
        jnz     .Lvec
.Ltail:
        mov     %r10, %rdx
        sub     $2, %rdx
        and     $3, %rdx                # m & 3 leftover elements
        jz      .Lrowdone
        .p2align 4
.Lsc:
        vmovsd  (%rsi), %xmm2
        vmovsd  -8(%rsi), %xmm3
        vmovsd  8(%rsi), %xmm4
        vmovsd  (%rsi,%rax), %xmm5
        vmovsd  (%rsi,%r10,8), %xmm6
        vmovsd  (%rsi,%r15), %xmm7
        vmovsd  (%rsi,%r11,8), %xmm8
        vaddsd  %xmm2, %xmm2, %xmm9
        vsubsd  %xmm9, %xmm8, %xmm8
        vaddsd  %xmm7, %xmm8, %xmm8
        vsubsd  %xmm9, %xmm6, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6
        vsubsd  %xmm9, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4
        vaddsd  %xmm6, %xmm8, %xmm8
        vaddsd  %xmm4, %xmm8, %xmm8
        vmulsd  %xmm0, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx)
        add     $8, %rsi
        add     $8, %rcx
        dec     %rdx
        jnz     .Lsc
.Lrowdone:
        # rows start 8n+8 bytes apart and we consumed 8+8m; delta = 16
        add     $16, %rsi
        add     $16, %rcx
        dec     %rbx
        jnz     .Ljloop
        lea     (%rbp,%r11,8), %rbp     # next src plane
        lea     (%r14,%r11,8), %r14     # next dst plane
        dec     %r12
        jnz     .Liloop
        # swap src/dst for the second sweep
        mov     %r8, %rdx
        mov     %r9, %r8
        mov     %rdx, %r9
        dec     %r13
        jnz     .Lpass
        dec     %rdi
        jnz     .Ltime

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   heat3d, . - heat3d

        .section .rodata
        .align 32
.Lc125:
        .double 0.125, 0.125, 0.125, 0.125

Notes on correctness and design:
- Per sweep, only interior elements of the destination are written, so boundaries of both arrays remain exactly as passed in.
- The second sweep reads B (including its untouched boundary values) and writes A, so after 2s sweeps per time step both arrays are back in their original roles — identical semantics to the straightforward A→B then B→A loops.
- 2A is computed as A+A, which is exact in binary floating point, matching 2.0*A bitwise.
- Loads/stores are unaligned-safe (vmovupd/vmovsd); the vector body still respects the −1/+1, ±n, ±n² neighbor offsets, and the last chunk never reads beyond element k=n−2’s neighbors.
- Works for any n ≥ 3 (a single interior element reduces to the scalar tail path) and any tsteps ≥ 1.
