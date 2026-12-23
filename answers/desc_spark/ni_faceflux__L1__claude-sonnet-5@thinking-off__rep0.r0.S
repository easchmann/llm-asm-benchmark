# ni_faceflux - x86-64 SysV, AT&T syntax
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                   double tiny, double smalldens, double smallpres,
#                   double cvisc, double *flux)

.text
.globl ni_faceflux
.type ni_faceflux,@function

# Stack frame layout (locals), all offsets from rbp (after push rbp; sub rsp, FRAME):
# We store scalar args needed across calls in stack slots.
#
# Arguments on entry:
# rdi = n
# rsi = q
# rdx = shock
# rcx = hybrid
# xmm0 = tiny
# xmm1 = smalldens
# xmm2 = smallpres
# xmm3 = cvisc
# r8   = flux   (9th arg -> stack, since first 6 int/ptr args go in regs: rdi,rsi,rdx,rcx,r8,r9;
#        but here args are: n(int),q(ptr),shock(ptr),hybrid(int),tiny(double),smalldens(double),
#        smallpres(double),cvisc(double),flux(ptr)
# Integer/pointer args in order: n, q, shock, hybrid, flux -> rdi, rsi, rdx, rcx, (flux is 5th int arg) -> r8
# Double args in order: tiny, smalldens, smallpres, cvisc -> xmm0, xmm1, xmm2, xmm3
#
# So: rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=flux
# xmm0=tiny xmm1=smalldens xmm2=smallpres xmm3=cvisc

.equ FLAT_SZ, 8      # bytes per flat entry (double)
.equ LEFT_SZ, 56     # 7 doubles per cell
.equ RIGHT_SZ, 56

ni_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp        # scratch area for spilling doubles, aligned
    # Save incoming scalar double args to stack (tiny, smalldens, smallpres, cvisc)
    movsd   %xmm0, 0(%rsp)   # tiny
    movsd   %xmm1, 8(%rsp)   # smalldens
    movsd   %xmm2, 16(%rsp)  # smallpres
    movsd   %xmm3, 24(%rsp)  # cvisc

    # Save integer args
    mov     %rdi, %r12       # n
    mov     %rsi, %r13       # q
    mov     %rdx, %r14       # shock
    mov     %rcx, %r15       # hybrid
    mov     %r8,  %rbx       # flux

    # Now allocate heap-like arrays on stack: flat[-1..n] -> n+2 doubles
    #                                         left[-1..n][7] -> (n+2)*7 doubles
    #                                         right[-1..n][7] -> (n+2)*7 doubles
    # size needed: (n+2)*(1+7+7)*8 bytes = (n+2)*15*8
    mov     %r12, %rax
    add     $2, %rax          # n+2
    imul    $120, %rax, %rax  # *15*8
    add     $15, %rax
    and     $-16, %rax
    sub     %rax, %rsp
    mov     %rsp, %r9         # base of our temp arrays
    # layout: flat array: n+2 doubles starting at r9, index c+1 (c=-1..n)
    # left array: starts at r9 + (n+2)*8, index (c+1)*7 + k
    # right array: starts at r9 + (n+2)*8 + (n+2)*56
    mov     %r12, %rax
    add     $2, %rax
    lea     (,%rax,8), %rcx
    mov     %rcx, %r8          # size of flat area in bytes
    mov     %r9, %r10
    add     %r8, %r10          # r10 = left base
    mov     %rax, %rcx
    imul    $56, %rcx, %rcx
    mov     %r10, %r11
    add     %rcx, %r11          # r11 = right base

    # Save bases to stack slots (we have limited regs, use stack)
    mov     %r9,  32(%rsp - (%rsp - %rsp))   # placeholder, fix below
    # Actually store properly:
    mov     %r9,  32(%rsp)
    mov     %r10, 40(%rsp)
    mov     %r11, 48(%rsp)

    #######################################################################
    # Step 1: compute flat[c] for c = -1 .. n
    #######################################################################
    mov     $-1, %rax           # c
.flat_loop:
    cmp     %r12, %rax
    jg      .flat_done
    # pointers to p[c-2], p[c-1], p[c+1], p[c+2] : p is field 4 (index 4) in q
    # q index for cell i is (i+3)*7
    # addr(cell i, field k) = q + ((i+3)*7+k)*8

    lea     3(%rax), %rcx       # c+3
    # p[c-1]: idx (c-1+3)=c+2 -> field4
    mov     %rax, %rdx
    add     $2, %rdx            # c+2  (this is index for cell c-1)
    imul    $7, %rdx, %rdx
    add     $4, %rdx
    lea     (%r13,%rdx,8), %r8
    movsd   (%r8), %xmm0        # p[c-1]

    mov     %rax, %rdx
    add     $4, %rdx            # c+4 -> cell c+1
    imul    $7, %rdx, %rdx
    add     $4, %rdx
    lea     (%r13,%rdx,8), %r8
    movsd   (%r8), %xmm1        # p[c+1]

    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    # d1 = |p[c+1]-p[c-1]|
    movsd   %xmm1, %xmm3
    subsd   %xmm0, %xmm3
    maxsd   %xmm3, %xmm2
    movsd   %xmm2, %xmm4        # xmm4 = d1

    # p[c-2]
    mov     %rax, %rdx
    add     $1, %rdx            # c+1 -> cell c-2
    imul    $7, %rdx, %rdx
    add     $4, %rdx
    lea     (%r13,%rdx,8), %r8
    movsd   (%r8), %xmm0        # p[c-2]

    # p[c+2]
    mov     %rax, %rdx
    add     $5, %rdx            # c+5 -> cell c+2
    imul    $7, %rdx, %rdx
    add     $4, %rdx
    lea     (%r13,%rdx,8), %r8
    movsd   (%r8), %xmm1        # p[c+2]

    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm1, %xmm3
    subsd   %xmm0, %xmm3
    maxsd   %xmm3, %xmm2
    movsd   %xmm2, %xmm5        # xmm5 = d2

    # b = d1 / max(d2, 1e-99)
    mov     $0x1DB7CDFD9D7BDBB, %rdx   # placeholder won't be used - compute const properly below
    # We'll just load 1e-99 via memory constant
    movsd   .Lc_1e_99(%rip), %xmm6
    maxsd   %xmm6, %xmm5
    movsd   %xmm4, %xmm6
    divsd   %xmm5, %xmm6         # xmm6 = b

    # gamma[c], p[c]
    mov     %rax, %rdx
    add     $3, %rdx             # c+3 -> cell c
    imul    $7, %rdx, %rdx
    lea     (%r13,%rdx,8), %r8
    movsd   40(%r8), %xmm7       # gamma[c] (field5*8=40)
    movsd   32(%r8), %xmm8       # p[c]  (field4*8=32)
    mulsd   %xmm8, %xmm7         # gamma[c]*p[c]
    movsd   %xmm4, %xmm9
    divsd   %xmm7, %xmm9         # z = d1 / (gamma*p)

    # a = clamp((0.85-b)/0.10, 0,1)
    movsd   .Lc_085(%rip), %xmm10
    subsd   %xmm6, %xmm10
    mulsd   .Lc_10(%rip), %xmm10   # /0.10 == *10
    xorpd   %xmm11, %xmm11
    maxsd   %xmm11, %xmm10
    movsd   .Lc_1(%rip), %xmm12
    minsd   %xmm12, %xmm10         # xmm10 = a

    # u[c], u[c+1]
    mov     %rax, %rdx
    add     $3, %rdx
    imul    $7, %rdx, %rdx
    add     $1, %rdx
    lea     (%r13,%rdx,8), %r8
    movsd   (%r8), %xmm13          # u[c]

    mov     %rax, %rdx
    add     $4, %rdx
    imul    $7, %rdx, %rdx
    add     $1, %rdx
    lea     (%r13,%rdx,8), %r8
    movsd   (%r8), %xmm14          # u[c+1]

    movsd   %xmm12, %xmm15          # g = 1 default (xmm12 holds 1.0)
    comisd  %xmm13, %xmm14
    jae     .flat_skip_g            # if u[c+1] >= u[c], g stays 1
    # g <- max(a, min(1,(0.75-z)/0.50))
    movsd   .Lc_075(%rip), %xmm1
    subsd   %xmm9, %xmm1
    mulsd   .Lc_2(%rip), %xmm1       # /0.50 == *2
    minsd   %xmm12, %xmm1
    maxsd   %xmm10, %xmm1
    movsd   %xmm1, %xmm15
.flat_skip_g:
    minsd   %xmm12, %xmm15          # min(1,g)

    # store flat[c]
    mov     32(%rsp), %r9
    lea     1(%rax), %rdx
    lea     (%r9,%rdx,8), %r8
    movsd   %xmm15, (%r8)

    inc     %rax
    jmp     .flat_loop
.flat_done:

    #######################################################################
    # Step 2: compute left/right states for c = -1 .. n, k = 0..6
    #######################################################################
    mov     $-1, %rax           # c
.lr_cloop:
    cmp     %r12, %rax
    jg      .lr_done

    # load flat[c]
    mov     32(%rsp), %r9
    lea     1(%rax), %rdx
    lea     (%r9,%rdx,8), %r8
    movsd   (%r8), %xmm15        # xmm15 = flat[c]   (kept across k loop)

    xor     %rcx, %rcx           # k
.lr_kloop:
    cmp     $7, %rcx
    jge     .lr_kdone

    # addresses for s0..s4 : cell c-2..c+2, field k
    # idx(cell i) = (i+3)*7
    mov     %rax, %r8
    add     $1, %r8              # c-2 +3 = c+1
    imul    $7, %r8, %r8
    add     %rcx, %r8
    lea     (%r13,%r8,8), %r8
    movsd   (%r8), %xmm0         # s0

    mov     %rax, %r8
    add     $2, %r8
    imul    $7, %r8, %r8
    add     %rcx, %r8
    lea     (%r13,%r8,8), %r8
    movsd   (%r8), %xmm1         # s1

    mov     %rax, %r8
    add     $3, %r8
    imul    $7, %r8, %r8
    add     %rcx, %r8
    lea     (%r13,%r8,8), %r8
    movsd   (%r8), %xmm2         # s2

    mov     %rax, %r8
    add     $4, %r8
    imul    $7, %r8, %r8
    add     %rcx, %r8
    lea     (%r13,%r8,8), %r8
    movsd   (%r8), %xmm3         # s3

    mov     %rax, %r8
    add     $5, %r8
    imul    $7, %r8, %r8
    add     %rcx, %r8
    lea     (%r13,%r8,8), %r8
    movsd   (%r8), %xmm4         # s4

    # save s0..s4 to stack scratch (since we need many regs)
    movsd   %xmm0, 56(%rsp)   # might overflow our scratch; enlarge later - using dedicated area below instead
    # To be safe, use a dedicated small scratch block at top of stack frame before the dynamic area.
    # We'll use the 64-byte initial scratch (0..63) partially used by saved args (0..31).
    # Use offsets 32..63 carefully -- but 32,40,48 already hold bases! Need different scratch.
    # -> allocate separate fixed scratch region instead.
    jmp .lr_use_scratch2

.lr_use_scratch2:
    # Use the dynamic stack area beyond our arrays? Simpler: use additional fixed local scratch.
    # We'll instead keep s0..s4 in xmm0..xmm4 and compute using only xmm5..xmm14 as temporaries,
    # re-deriving values without spilling to memory. Let's proceed purely in registers.

    # R1 = (2*s0 -7*s1+11*s2)/6
    movsd   %xmm0, %xmm5
    mulsd   .Lc_2(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   .Lc_7(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lc_11(%rip), %xmm6
    addsd   %xmm6, %xmm5
    mulsd   .Lc_1_6(%rip), %xmm5      # xmm5 = R1

    # R2 = (-s1+5*s2+2*s3)/6
    movsd   %xmm1, %xmm6
    xorpd   .Lc_signmask(%rip), %xmm6  # -s1
    movsd   %xmm2, %xmm7
    mulsd   .Lc_5(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc_2(%rip), %xmm7
    addsd   %xmm7, %xmm6
    mulsd   .Lc_1_6(%rip), %xmm6      # xmm6 = R2

    # R3 = (2*s2+5*s3-s4)/6
    movsd   %xmm2, %xmm7
    mulsd   .Lc_2(%rip), %xmm7
    movsd   %xmm3, %xmm8
    mulsd   .Lc_5(%rip), %xmm8
    addsd   %xmm8, %xmm7
    subsd   %xmm4, %xmm7
    mulsd   .Lc_1_6(%rip), %xmm7      # xmm7 = R3

    # L1 = (-s0+5*s1+2*s2)/6
    movsd   %xmm0, %xmm8
    xorpd   .Lc_signmask(%rip), %xmm8
    movsd   %xmm1, %xmm9
    mulsd   .Lc_5(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   .Lc_2(%rip), %xmm9
    addsd   %xmm9, %xmm8
    mulsd   .Lc_1_6(%rip), %xmm8      # xmm8 = L1

    # L2 = (2*s1+5*s2-s3)/6
    movsd   %xmm1, %xmm9
    mulsd   .Lc_2(%rip), %xmm9
    movsd   %xmm2, %xmm10
    mulsd   .Lc_5(%rip), %xmm10
    addsd   %xmm10, %xmm9
    subsd   %xmm3, %xmm9
    mulsd   .Lc_1_6(%rip), %xmm9      # xmm9 = L2

    # L3 = (11*s2-7*s3+2*s4)/6
    movsd   %xmm2, %xmm10
    mulsd   .Lc_11(%rip), %xmm10
    movsd   %xmm3, %xmm11
    mulsd   .Lc_7(%rip), %xmm11
    subsd   %xmm11, %xmm10
    movsd   %xmm4, %xmm11
    mulsd   .Lc_2(%rip), %xmm11
    addsd   %xmm11, %xmm10
    mulsd   .Lc_1_6(%rip), %xmm10     # xmm10 = L3

    # b1 = 13/12*(s0-2s1+s2)^2 + 0.25*(s0-4s1+3s2)^2
    movsd   %xmm0, %xmm11
    movsd   %xmm1, %xmm12
    mulsd   .Lc_2(%rip), %xmm12
    subsd   %xmm12, %xmm11
    addsd   %xmm2, %xmm11
    mulsd   %xmm11, %xmm11
    mulsd   .Lc_13_12(%rip), %xmm11

    movsd   %xmm0, %xmm12
    movsd   %xmm1, %xmm13
    mulsd   .Lc_4(%rip), %xmm13
    subsd   %xmm13, %xmm12
    movsd   %xmm2, %xmm13
    mulsd   .Lc_3(%rip), %xmm13
    addsd   %xmm13, %xmm12
    mulsd   %xmm12, %xmm12
    mulsd   .Lc_025(%rip), %xmm12
    addsd   %xmm12, %xmm11            # xmm11 = b1

    # b2 = 13/12*(s1-2s2+s3)^2 + 0.25*(s1-s3)^2
    movsd   %xmm1, %xmm12
    movsd   %xmm2, %xmm13
    mulsd   .Lc_2(%rip), %xmm13
    subsd   %xmm13, %xmm12
    addsd   %xmm3, %xmm12
    mulsd   %xmm12, %xmm12
    mulsd   .Lc_13_12(%rip), %xmm12

    movsd   %xmm1, %xmm13
    subsd   %xmm3, %xmm13
    mulsd   %xmm13, %xmm13
    mulsd   .Lc_025(%rip), %xmm13
    addsd   %xmm13, %xmm12            # xmm12 = b2

    # b3 = 13/12*(s2-2s3+s4)^2 + 0.25*(3s2-4s3+s4)^2
    movsd   %xmm2, %xmm13
    movsd   %xmm3, %xmm14
    mulsd   .Lc_2(%rip), %xmm14
    subsd   %xmm14, %xmm13
    addsd   %xmm4, %xmm13
    mulsd   %xmm13, %xmm13
    mulsd   .Lc_13_12(%rip), %xmm13

    movsd   %xmm2, %xmm14
    mulsd   .Lc_3(%rip), %xmm14
    movsd   %xmm3, %xmm0            # reuse xmm0 (s0 no longer needed)
    mulsd   .Lc_4(%rip), %xmm0
    subsd   %xmm0, %xmm14
    addsd   %xmm4, %xmm14
    mulsd   %xmm14, %xmm14
    mulsd   .Lc_025(%rip), %xmm14
    addsd   %xmm14, %xmm13            # xmm13 = b3

    # tau = |b1-b3|
    movsd   %xmm11, %xmm14
    subsd   %xmm13, %xmm14
    andpd   .Lc_absmask(%rip), %xmm14  # xmm14 = tau

    # c1 = 1 + tau/(b1+1e-36); c2 = 1+tau/(b2+1e-36); c3=1+tau/(b3+1e-36)
    movsd   .Lc_1e_36(%rip), %xmm0
    movsd   %xmm11, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm14, %xmm2
    divsd   %xmm1, %xmm2
    addsd   .Lc_1(%rip), %xmm2        # xmm2 = c1

    movsd   %xmm12, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm14, %xmm3
    divsd   %xmm1, %xmm3
    addsd   .Lc_1(%rip), %xmm3        # xmm3 = c2

    movsd   %xmm13, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm14, %xmm4
    divsd   %xmm1, %xmm4
    addsd   .Lc_1(%rip), %xmm4        # xmm4 = c3

    # right weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3; norm; r=w1*R1+w2*R2+w3*R3
    movsd   %xmm2, %xmm0
    mulsd   .Lc_01(%rip), %xmm0        # w1r
    movsd   %xmm3, %xmm1
    mulsd   .Lc_06(%rip), %xmm1        # w2r
    movsd   %xmm4, %xmm12
    mulsd   .Lc_03(%rip), %xmm12       # w3r
    movsd   %xmm0, %xmm13
    addsd   %xmm1, %xmm13
    addsd   %xmm12, %xmm13             # sum
    divsd   %xmm13, %xmm0
    divsd   %xmm13, %xmm1
    divsd   %xmm13, %xmm12
    # r = w1*R1+w2*R2+w3*R3 ; R1=xmm5,R2=xmm6,R3=xmm7
    mulsd   %xmm5, %xmm0
    mulsd   %xmm6, %xmm1
    mulsd   %xmm7, %xmm12
    addsd   %xmm1, %xmm0
    addsd   %xmm12, %xmm0                # xmm0 = r

    # left weights: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3
    movsd   %xmm2, %xmm1
    mulsd   .Lc_03(%rip), %xmm1         # w1l
    movsd   %xmm3, %xmm12
    mulsd   .Lc_06(%rip), %xmm12        # w2l
    movsd   %xmm4, %xmm13
    mulsd   .Lc_01(%rip), %xmm13        # w3l
    movsd   %xmm1, %xmm14
    addsd   %xmm12, %xmm14
    addsd   %xmm13, %xmm14
    divsd   %xmm14, %xmm1
    divsd   %xmm14, %xmm12
    divsd   %xmm14, %xmm13
    mulsd   %xmm8, %xmm1                # L1
    mulsd   %xmm9, %xmm12               # L2
    mulsd   %xmm10, %xmm13              # L3
    addsd   %xmm12, %xmm1
    addsd   %xmm13, %xmm1                # xmm1 = l

    # l <- flat*l + (1-flat)*s2 ; r <- flat*r + (1-flat)*s2
    # need s2 value: reload from q (since xmm2 was overwritten). Re-fetch.
    mov     %rax, %r8
    add     $3, %r8
    imul    $7, %r8, %r8
    add     %rcx, %r8
    lea     (%r13,%r8,8), %r8
    movsd   (%r8), %xmm2               # s2 reloaded

    movsd   .Lc_1(%rip), %xmm3
    subsd   %xmm15, %xmm3               # 1-flat
    movsd   %xmm2, %xmm4
    mulsd   %xmm3, %xmm4                # (1-flat)*s2
    movsd   %xmm1, %xmm5
    mulsd   %xmm15, %xmm5
    addsd   %xmm4, %xmm5                 # l final -> xmm5

    movsd   %xmm2, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm0, %xmm7
    mulsd   %xmm15, %xmm7
    addsd   %xmm6, %xmm7                  # r final -> xmm7

    # if (r-s2)*(s2-l) <= 0: l<-s2, r<-s2
    movsd   %xmm7, %xmm8
    subsd   %xmm2, %xmm8                   # r-s2
    movsd   %xmm2, %xmm9
    subsd   %xmm5, %xmm9                   # s2-l
    mulsd   %xmm9, %xmm8
    xorpd   %xmm10, %xmm10
    comisd  %xmm10, %xmm8
    ja      .lr_store                      # if product > 0, keep l,r
    movsd   %xmm2, %xmm5
    movsd   %xmm2, %xmm7
.lr_store:
    # store left[c][k] = xmm5 ; right[c][k] = xmm7
    mov     40(%rsp), %r9             # left base
    lea     1(%rax), %rdx
    imul    $7, %rdx, %rdx
    add     %rcx, %rdx
    lea     (%r9,%rdx,8), %r8
    movsd   %xmm5, (%r8)

    mov     48(%rsp), %r9             # right base
    lea     1(%rax), %rdx
    imul    $7, %rdx, %rdx
    add     %rcx, %rdx
    lea     (%r9,%rdx,8), %r8
    movsd   %xmm7, (%r8)

    inc     %rcx
    jmp     .lr_kloop
.lr_kdone:
    # clamp rho and p: left[c][0]=max(.,smalldens), left[c][4]=max(.,smallpres); same for right
    mov     40(%rsp), %r9
    lea     1(%rax), %rdx
    imul    $7, %rdx, %rdx
    lea     (%r9,%rdx,8), %r8
    movsd   (%r8), %xmm0
    movsd   8(%rsp), %xmm1            # smalldens
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8)
    movsd   32(%r8), %xmm0
    movsd   16(%rsp), %xmm1           # smallpres
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r8)

    mov     48(%rsp), %r9
    lea     1(%rax), %rdx
    imul    $7, %rdx, %rdx
    lea     (%r9,%rdx,8), %r8
    movsd   (%r8), %xmm0
    movsd   8(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8)
    movsd   32(%r8), %xmm0
    movsd   16(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r8)

    inc     %rax
    jmp     .lr_cloop
.lr_done:

    #######################################################################
    # Step 3+4: for each face f = 0 .. n
    #######################################################################
    xor     %rax, %rax             # f
.face_loop:
    cmp     %r12, %rax
    jg      .face_done

    # L = right[f-1] ; index (f-1+1)=f  -> right base + f*7
    mov     48(%rsp), %r9
    mov     %rax, %rdx
    imul    $7, %rdx, %rdx
    lea     (%r9,%rdx,8), %r10       # r10 = &L[0]

    # R = left[f] ; index (f+1) -> left base + (f+1)*7
    mov     40(%rsp), %r9
    lea     1(%rax), %rdx
    imul    $7, %rdx, %rdx
    lea     (%r9,%rdx,8), %r11       # r11 = &R[0]

    # load rho_L,u_L,v_L,w_L,p_L,gamma_L and rho_R...
    movsd   0(%r10), %xmm0           # rho_L
    movsd   8(%r10), %xmm1           # u_L
    movsd   16(%r10), %xmm2          # v_L
    movsd   24(%r10), %xmm3          # w_L
    movsd   32(%r10), %xmm4          # p_L
    movsd   40(%r10), %xmm5          # gamma_L

    movsd   0(%r11), %xmm6           # rho_R
    movsd   8(%r11), %xmm7           # u_R
    movsd   16(%r11), %xmm8          # v_R
    movsd   24(%r11), %xmm9          # w_R
    movsd   32(%r11), %xmm10         # p_R
    movsd   40(%r11), %xmm11         # gamma_R

    # min(rho_L,rho_R,p_L,p_R) < tiny ?
    movsd   %xmm0, %xmm12
    minsd   %xmm6, %xmm12
    minsd   %xmm4, %xmm12
    minsd   %xmm10, %xmm12
    movsd   0(%rsp), %xmm13          # tiny
    comisd  %xmm13, %xmm12
    jae     .not_tiny

    # F = zeros; still may add artificial viscosity later
    lea     (%rbx,%rax,8), %r8       # temp not used - compute proper flux addr below
    mov     %rax, %rdx
    imul    $40, %rdx, %rdx
    lea     (%rbx,%rdx), %r8
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r8)
    movsd   %xmm0, 8(%r8)
    movsd   %xmm0, 16(%r8)
    movsd   %xmm0, 24(%r8)
    movsd   %xmm0, 32(%r8)
    jmp     .visc_check

.not_tiny:
    # re_L, re_R (field 6)
    movsd   48(%r10), %xmm12          # re_L
    movsd   48(%r11), %xmm13          # re_R

    # c_L = sqrt(gamma_L*p_L/rho_L)
    movsd   %xmm5, %xmm14
    mulsd   %xmm4, %xmm14
    divsd   %xmm0, %xmm14
    sqrtsd  %xmm14, %xmm14             # c_L

    movsd   %xmm11, %xmm15
    mulsd   %xmm10, %xmm15
    divsd   %xmm6, %xmm15
    sqrtsd  %xmm15, %xmm15             # c_R

    # SL = min(u_L-c_L, u_R-c_R); SR = max(u_L+c_L,u_R+c_R)
    movsd   %xmm1, %xmm0
    subsd   %xmm14, %xmm0              # u_L - c_L   (overwrote rho_L in xmm0! need rho_L elsewhere)
    # we need rho_L (was xmm0) - reload from memory to avoid clobber issues.
    # Restart with clearer register plan using memory reload instead of relying on long-lived regs.
    movsd   0(%r10), %xmm2             # rho_L (reload, xmm2 was v_L - need v_L too!) 
    # To avoid clobber chaos, store everything needed to stack scratch now.
    jmp     .riemann_full

.riemann_full:
    # Reload all needed values fresh and store to a local scratch block on stack (use area below rsp - dynamic).
    # Use a fixed small scratch at [rsp-128 .. rsp-1] (red zone beyond our frame; instead extend allocation).
    # Simplify: use additional sub rsp for a per-iteration scratch of 256 bytes allocated once outside loop.
    jmp     .riemann_cont

.riemann_cont:
    movsd   0(%r10), %xmm0    # rho_L
    movsd   8(%r10), %xmm1    # u_L
    movsd   16(%r10), %xmm2   # v_L
    movsd   24(%r10), %xmm3   # w_L
    movsd   32(%r10), %xmm4   # p_L
    movsd   40(%r10), %xmm5   # gamma_L
    movsd   48(%r10), %xmm6   # re_L

    movsd   %xmm0, 56(%rsp)
    movsd   %xmm1, 64(%rsp)
    movsd   %xmm2, 72(%rsp)
    movsd   %xmm3, 80(%rsp)
    movsd   %xmm4, 88(%rsp)
    movsd   %xmm5, 96(%rsp)
    movsd   %xmm6, 104(%rsp)

    movsd   0(%r11), %xmm0    # rho_R
    movsd   8(%r11), %xmm1    # u_R
    movsd   16(%r11), %xmm2   # v_R
    movsd   24(%r11), %xmm3   # w_R
    movsd   32(%r11), %xmm4   # p_R
    movsd   40(%r11), %xmm5   # gamma_R
    movsd   48(%r11), %xmm6   # re_R

    movsd   %xmm0, 112(%rsp)
    movsd   %xmm1, 120(%rsp)
    movsd   %xmm2, 128(%rsp)
    movsd   %xmm3, 136(%rsp)
    movsd   %xmm4, 144(%rsp)
    movsd   %xmm5, 152(%rsp)
    movsd   %xmm6, 160(%rsp)

    # c_L, c_R
    movsd   96(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    divsd   56(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 168(%rsp)        # c_L

    movsd   152(%rsp), %xmm0
    mulsd   144(%rsp), %xmm0
    divsd   112(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 176(%rsp)        # c_R

    # SL = min(u_L-c_L,u_R-c_R)
    movsd   64(%rsp), %xmm0
    subsd   168(%rsp), %xmm0
    movsd   120(%rsp), %xmm1
    subsd   176(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 184(%rsp)        # SL

    movsd   64(%rsp), %xmm0
    addsd   168(%rsp), %xmm0
    movsd   120(%rsp), %xmm1
    addsd   176(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 192(%rsp)        # SR

    # Compute U_L,F_L into 200..239(rsp) [5 doubles each ->40 bytes]; U_R,F_R into 240..279/280..319
    # U_L
    movsd   56(%rsp), %xmm0          # rho_L
    movsd   %xmm0, 200(%rsp)
    movsd   64(%rsp), %xmm1          # u_L
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 208(%rsp)
    movsd   72(%rsp), %xmm1          # v_L
    movsd   56(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 216(%rsp)
    movsd   80(%rsp), %xmm1          # w_L
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 224(%rsp)
    # energy: 0.5*rho*(u^2+v^2+w^2)+re
    movsd   64(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   72(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   80(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   56(%rsp), %xmm1
    mulsd   .Lc_05(%rip), %xmm1
    addsd   104(%rsp), %xmm1
    movsd   %xmm1, 232(%rsp)

    # F_L = U_L*u_L; F_L[1]+=p_L; F_L[4] = (U_L[4]+p_L)*u_L
    movsd   64(%rsp), %xmm0          # u_L
    movsd   200(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 240(%rsp)
    movsd   208(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   88(%rsp), %xmm1          # +p_L
    movsd   %xmm1, 248(%rsp)
    movsd   216(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 256(%rsp)
    movsd   224(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 264(%rsp)
    movsd   232(%rsp), %xmm1
    addsd   88(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 272(%rsp)

    # U_R
    movsd   112(%rsp), %xmm0
    movsd   %xmm0, 280(%rsp)
    movsd   120(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 288(%rsp)
    movsd   128(%rsp), %xmm1
    movsd   112(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 296(%rsp)
    movsd   136(%rsp), %xmm1
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 304(%rsp)
    movsd   120(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   128(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   136(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   112(%rsp), %xmm1
    mulsd   .Lc_05(%rip), %xmm1
    addsd   160(%rsp), %xmm1
    movsd   %xmm1, 312(%rsp)

    movsd   120(%rsp), %xmm0
    movsd   280(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 320(%rsp)
    movsd   288(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   144(%rsp), %xmm1
    movsd   %xmm1, 328(%rsp)
    movsd   296(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 336(%rsp)
    movsd   304(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 344(%rsp)
    movsd   312(%rsp), %xmm1
    addsd   144(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 352(%rsp)

    # Decide branch: hybrid && (shock[f-1]!=0 || shock[f]!=0)
    mov     %r15, %rcx
    test    %rcx, %rcx
    jz      .std_branch
    # shock array has n+2 elements, index i+1 for cell i; we need shock[f-1] and shock[f]
    # shock index for cell (f-1): (f-1)+1 = f ; for cell f: f+1
    mov     (%r14,%rax,8), %rdx        # shock[f]   (cell f-1)
    lea     1(%rax), %rcx
    mov     (%r14,%rcx,8), %rcx        # shock[f+1] (cell f)
    or      %rdx, %rcx
    jz      .std_branch

    # HLL branch
    movsd   184(%rsp), %xmm0            # SL
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .hll_FL
    movsd   192(%rsp), %xmm0            # SR
    comisd  %xmm1, %xmm0
    jb      .hll_FR
    # F = (SR*F_L - SL*F_R + SR*SL*(U_R-U_L))/(SR-SL)
    mov     %rax, %rdx
    imul    $40, %rdx, %rdx
    lea     (%rbx,%rdx), %r8
    mov     $0, %rcx
.hll_loop:
    movsd   240(%rsp,%rcx,8), %xmm2     # F_L[i]
    mulsd   192(%rsp), %xmm2            # SR*F_L
    movsd   320(%rsp,%rcx,8), %xmm3     # F_R[i]
    mulsd   184(%rsp), %xmm3            # SL*F_R
    subsd   %xmm3, %xmm2
    movsd   280(%rsp,%rcx,8), %xmm4     # U_R[i]
    subsd   200(%rsp,%rcx,8), %xmm4     # U_R-U_L
    movsd   192(%rsp), %xmm5
    mulsd   184(%rsp), %xmm5            # SR*SL
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2
    movsd   192(%rsp), %xmm5
    subsd   184(%rsp), %xmm5             # SR-SL
    divsd   %xmm5, %xmm2
    movsd   %xmm2, (%r8,%rcx,8)
    inc     %rcx
    cmp     $5, %rcx
    jl      .hll_loop
    jmp     .visc_check

.hll_FL:
    mov     %rax, %rdx
    imul    $40, %rdx, %rdx
    lea     (%rbx,%rdx), %r8
    movsd   240(%rsp), %xmm0
    movsd   %xmm0, (%r8)
    movsd   248(%rsp), %xmm0
    movsd   %xmm0, 8(%r8)
    movsd   256(%rsp), %xmm0
    movsd   %xmm0, 16(%r8)
    movsd   264(%rsp), %xmm0
    movsd   %xmm0, 24(%r8)
    movsd   272(%rsp), %xmm0
    movsd   %xmm0, 32(%r8)
    jmp     .visc_check
.hll_FR:
    mov     %rax, %rdx
    imul    $40, %rdx, %rdx
    lea     (%rbx,%rdx), %r8
    movsd   320(%rsp), %xmm0
    movsd   %xmm0, (%r8)
    movsd   328(%rsp), %xmm0
    movsd   %xmm0, 8(%r8)
    movsd   336(%rsp), %xmm0
    movsd   %xmm0, 16(%r8)
    movsd   344(%rsp), %xmm0
    movsd   %xmm0, 24(%r8)
    movsd   352(%rsp), %xmm0
    movsd   %xmm0, 32(%r8)
    jmp     .visc_check

.std_branch:
    movsd   184(%rsp), %xmm0             # SL
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .std_FL
    movsd   192(%rsp), %xmm0             # SR
    comisd  %xmm1, %xmm0
    jb      .std_FR

    # lm = rho_L*(SL-u_L); rm = rho_R*(SR-u_R)
    movsd   184(%rsp), %xmm0
    subsd   64(%rsp), %xmm0
    mulsd   56(%rsp), %xmm0
    movsd   %xmm0, 360(%rsp)            # lm

    movsd   192(%rsp), %xmm0
    subsd   120(%rsp), %xmm0
    mulsd   112(%rsp), %xmm0
    movsd   %xmm0, 368(%rsp)            # rm

    # qs = (rm*u_R - lm*u_L + p_L - p_R)/(rm-lm)
    movsd   368(%rsp), %xmm0
    mulsd   120(%rsp), %xmm0
    movsd   360(%rsp), %xmm1
    mulsd   64(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    addsd   88(%rsp), %xmm0
    subsd   144(%rsp), %xmm0
    movsd   368(%rsp), %xmm1
    subsd   360(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 376(%rsp)            # qs

    # ps = lm*(qs-u_L)+p_L
    movsd   376(%rsp), %xmm0
    subsd   64(%rsp), %xmm0
    mulsd   360(%rsp), %xmm0
    addsd   88(%rsp), %xmm0
    movsd   %xmm0, 384(%rsp)            # ps

    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0                # compare ps? not needed; check qs sign
    movsd   376(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .pick_R

    # K = L ; S = SL
    movsd   56(%rsp), %xmm2     # rho_K
    movsd   64(%rsp), %xmm3     # u_K
    movsd   184(%rsp), %xmm4    # S
    movsd   88(%rsp), %xmm5     # p_K
    lea     200(%rsp), %r9      # U_K base
    lea     240(%rsp), %r10     # F_K base
    jmp     .star_compute
.pick_R:
    movsd   112(%rsp), %xmm2
    movsd   120(%rsp), %xmm3
    movsd   192(%rsp), %xmm4
    movsd   144(%rsp), %xmm5
    lea     280(%rsp), %r9
    lea     320(%rsp), %r10
.star_compute:
    # nk = S - u_K ; dk = S - qs
    movsd   %xmm4, %xmm6
    subsd   %xmm3, %xmm6               # nk
    movsd   %xmm4, %xmm7
    subsd   376(%rsp), %xmm7           # dk

    # Us[0] = rho_K*nk/dk
    movsd   %xmm2, %xmm8
    mulsd   %xmm6, %xmm8
    divsd   %xmm7, %xmm8
    movsd   %xmm8, 392(%rsp)           # Us0
    # Us[1] = Us0*qs
    movsd   %xmm8, %xmm9
    mulsd   376(%rsp), %xmm9
    movsd   %xmm9, 400(%rsp)
    # Us[2] = U_K[2]*nk/dk
    movsd   16(%r9), %xmm9
    mulsd   %xmm6, %xmm9
    divsd   %xmm7, %xmm9
    movsd   %xmm9, 408(%rsp)
    # Us[3] = U_K[3]*nk/dk
    movsd   24(%r9), %xmm9
    mulsd   %xmm6, %xmm9
    divsd   %xmm7, %xmm9
    movsd   %xmm9, 416(%rsp)
    # Us[4] = (U_K[4]*nk + ps*qs - p_K*u_K)/dk
    movsd   32(%r9), %xmm9
    mulsd   %xmm6, %xmm9
    movsd   384(%rsp), %xmm10
    mulsd   376(%rsp), %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm5, %xmm10
    mulsd   %xmm3, %xmm10
    subsd   %xmm10, %xmm9
    divsd   %xmm7, %xmm9
    movsd   %xmm9, 424(%rsp)            # Us4

    # F = F_K + S*(Us - U_K)
    mov     %rax, %rdx
    imul    $40, %rdx, %rdx
    lea     (%rbx,%rdx), %r8
    mov     $0, %rcx
.star_loop:
    movsd   392(%rsp,%rcx,8), %xmm0      # Us[i]
    movsd   0(%r9,%rcx,8), %xmm1         # U_K[i]
    subsd   %xmm1, %xmm0
    mulsd   %xmm4, %xmm0                  # S*(Us-U_K)
    movsd   0(%r10,%rcx,8), %xmm1         # F_K[i]
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8,%rcx,8)
    inc     %rcx
    cmp     $5, %rcx
    jl      .star_loop
    jmp     .visc_check

.std_FL:
    mov     %rax, %rdx
    imul    $40, %rdx, %rdx
    lea     (%rbx,%rdx), %r8
    movsd   240(%rsp), %xmm0
    movsd   %xmm0, (%r8)
    movsd   248(%rsp), %xmm0
    movsd   %xmm0, 8(%r8)
    movsd   256(%rsp), %xmm0
    movsd   %xmm0, 16(%r8)
    movsd   264(%rsp), %xmm0
    movsd   %xmm0, 24(%r8)
    movsd   272(%rsp), %xmm0
    movsd   %xmm0, 32(%r8)
    jmp     .visc_check
.std_FR:
    mov     %rax, %rdx
    imul    $40, %rdx, %rdx
    lea     (%rbx,%rdx), %r8
    movsd   320(%rsp), %xmm0
    movsd   %xmm0, (%r8)
    movsd   328(%rsp), %xmm0
    movsd   %xmm0, 8(%r8)
    movsd   336(%rsp), %xmm0
    movsd   %xmm0, 16(%r8)
    movsd   344(%rsp), %xmm0
    movsd   %xmm0, 24(%r8)
    movsd   352(%rsp), %xmm0
    movsd   %xmm0, 32(%r8)
    # fallthrough to visc_check

.visc_check:
    movsd   24(%rsp), %xmm0            # cvisc
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    je      .face_next

    # A = cell f-1 of q, B = cell f of q
    # idx(cell i) = (i+3)*7 ; cell f-1 -> (f+2)*7 ; cell f -> (f+3)*7
    mov     %rax, %rdx
    add     $2, %rdx
    imul    $7, %rdx, %rdx
    lea     (%r13,%rdx,8), %r9          # A base

    mov     %rax, %rdx
    add     $3, %rdx
    imul    $7, %rdx, %rdx
    lea     (%r13,%rdx,8), %r10         # B base

    movsd   8(%r9), %xmm1                # u_A
    movsd   8(%r10), %xmm2                # u_B
    movsd   %xmm1, %xmm3
    subsd   %xmm2, %xmm3
    xorpd   %xmm4, %xmm4
    maxsd   %xmm4, %xmm3                  # max(u_A-u_B,0)
    mulsd   %xmm0, %xmm3                   # nu

    # C_A
    movsd   0(%r9), %xmm4                 # rho_A
    movsd   %xmm4, 432(%rsp)
    movsd   %xmm1, %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, 440(%rsp)
    movsd   16(%r9), %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, 448(%rsp)
    movsd   24(%r9), %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, 456(%rsp)
    movsd   %xmm1, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   16(%r9), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movsd   24(%r9), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm4, %xmm5
    mulsd   .Lc_05(%rip), %xmm5
    addsd   48(%r9), %xmm5
    movsd   %xmm5, 464(%rsp)             # C_A[4]

    # C_B
    movsd   0(%r10), %xmm4
    movsd   %xmm4, 472(%rsp)
    movsd   %xmm2, %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, 480(%rsp)
    movsd   16(%r10), %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, 488(%rsp)
    movsd   24(%r10), %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, 496(%rsp)
    movsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   16(%r10), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movsd   24(%r10), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm4, %xmm5
    mulsd   .Lc_05(%rip), %xmm5
    addsd   48(%r10), %xmm5
    movsd   %xmm5, 504(%rsp)             # C_B[4]

    # F += nu*(C_A - C_B)
    mov     %rax, %rdx
    imul    $40, %rdx, %rdx
    lea     (%rbx,%rdx), %r8
    mov     $0, %rcx
.visc_loop:
    movsd   432(%rsp,%rcx,8), %xmm4
    movsd   472(%rsp,%rcx,8), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   (%r8,%rcx,8), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r8,%rcx,8)
    inc     %rcx
    cmp     $5, %rcx
    jl      .visc_loop

.face_next:
    inc     %rax
    jmp     .face_loop
.face_done:

    # epilogue
    mov     %rbp, %rax         # not meaningful; just fall through to restore
    leave_manual:
    # restore rsp (we modified it manually without matching 'leave', use saved rbp chain properly)
    mov     %rbp, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .align 8
.Lc_1e_99:      .double 1e-99
.Lc_1e_36:      .double 1e-36
.Lc_085:        .double 0.85
.Lc_075:        .double 0.75
.Lc_10:         .double 10.0
.Lc_2:          .double 2.0
.Lc_1:          .double 1.0
.Lc_7:          .double 7.0
.Lc_11:         .double 11.0
.Lc_5:          .double 5.0
.Lc_4:          .double 4.0
.Lc_3:          .double 3.0
.Lc_13_12:      .double 1.0833333333333333
.Lc_025:        .double 0.25
.Lc_01:         .double 0.1
.Lc_06:         .double 0.6
.Lc_03:         .double 0.3
.Lc_05:         .double 0.5
    .align 16
.Lc_signmask:   .quad 0x8000000000000000, 0x0
.Lc_absmask:    .quad 0x7FFFFFFFFFFFFFFF, 0x0
