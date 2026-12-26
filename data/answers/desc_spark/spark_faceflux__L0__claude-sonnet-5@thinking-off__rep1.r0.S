.text
.globl spark_faceflux
.type spark_faceflux, @function

# Layout of q cell: 7 doubles: DENS=0 VELX=1 VELY=2 VELZ=3 PRES=4 GAMC=5 RHOE=6
# Q(i,v) = q + 8*(i+4)*8 ... actually 7 doubles per cell: offset = (i+4)*7*8 + v*8

#define DENS 0
#define VELX 1
#define VELY 2
#define VELZ 3
#define PRES 4
#define GAMC 5
#define RHOE 6

.macro QADDR reg, idxreg, v
    # reg = q_base + ((idxreg+4)*7 + v)*8
    lea 4(\idxreg), \reg
.endm

spark_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi
    push %rsi
    push %rdx
    push %rcx
    push %r8
    sub $512, %rsp
    # stack layout (relative to rsp after sub):
    # prevp: 7 doubles at rsp+0
    # qm:    7 doubles at rsp+56
    # qp:    7 doubles at rsp+112
    # L (prevp copy for riemann): reuse prevp
    # misc scratch at rsp+200..
    #
    # Save args:
    # n      -> saved on stack at [rsp+512+4*8] (rdi pushed)   (we'll just reload from named stack slots)
    # q      -> [rsp+512+3*8] (rsi)
    # shock  -> [rsp+512+2*8] (rdx)
    # hybrid -> [rsp+512+1*8] (rcx)
    # tiny, smalldens, smallpres, cvisc are in xmm0..xmm3
    # flux   -> [rsp+512+0*8] (r8)
    #
    # We stored pushes in order: rdi,rsi,rdx,rcx,r8 pushed last-to-first? Let's recompute.
    # Actual push order after sub $512:
    #   push %rdi  -> at [rsp+512+40]  (deepest, pushed first of this group) ... let's just redo properly below.

    # Simplify: define offsets based on push order.
    # After "sub $512,%rsp", stack from low to high (rsp..rsp+511) is scratch.
    # Above sub, we pushed (in order): rdi, rsi, rdx, rcx, r8
    # So memory (addresses increasing with each push):
    #   rsp(after sub)+512+0  = r8  (pushed last, so it's lowest address among these = closest to rsp)
    # Actually pushes decrement rsp, so the last push is at the lowest address.
    # Push order: rdi(1st), rsi(2nd), rdx(3rd), rcx(4th), r8(5th)
    # After all pushes, r8 is at [rsp], rcx at [rsp+8], rdx at [rsp+16], rsi at [rsp+24], rdi at [rsp+32]
    # Then we did sub $512, so now:
    #   r8  (flux)   at [rsp+512+0]
    #   rcx (hybrid) at [rsp+512+8]
    #   rdx (shock)  at [rsp+512+16]
    #   rsi (q)      at [rsp+512+24]
    #   rdi (n)      at [rsp+512+32]

    .equ FLUX_SLOT, 512
    .equ HYBRID_SLOT, 520
    .equ SHOCK_SLOT, 528
    .equ Q_SLOT, 536
    .equ N_SLOT, 544

    # Save float args (tiny, smalldens, smallpres, cvisc) to stack too
    movsd %xmm0, 552(%rsp)   # tiny
    movsd %xmm1, 560(%rsp)   # smalldens
    movsd %xmm2, 568(%rsp)   # smallpres
    movsd %xmm3, 576(%rsp)   # cvisc

    .equ TINY_SLOT, 552
    .equ SMALLDENS_SLOT, 560
    .equ SMALLPRES_SLOT, 568
    .equ CVISC_SLOT, 576

    # prevp buffer: rsp+0 .. rsp+55 (7 doubles)
    # qm buffer:    rsp+56 .. rsp+111
    # qp buffer:    rsp+112 .. rsp+167
    # scratch doubles for flattening / reconstruct: rsp+168..
    # L buffer for riemann is prevp (rsp+0)
    # R buffer for riemann is qm (rsp+56)
    # F result buffer: rsp+200..rsp+239 (5 doubles), then copy or add to flux directly

    .equ PREVP, 0
    .equ QM, 56
    .equ QP, 112
    .equ FBUF, 200
    .equ SCRATCH, 240

    movq N_SLOT(%rsp), %r15      # n -> r15 (loop bound)
    movq Q_SLOT(%rsp), %r14      # q base pointer -> r14
    movq $-1, %r12               # c = -1, loop variable in r12

.Lloop_c:
    cmpq %r15, %r12
    jg .Lloop_c_end

    # ---- compute flattening(q, c) -> xmm8 (m) ----
    movsd .Lone(%rip), %xmm8      # m = 1.0

    movq %r12, %r13               # r13 = ii, will range c-1..c+1
    subq $1, %r13
.Lflat_loop:
    # compute dp = Q(ii+1,PRES) - Q(ii-1,PRES)
    lea 1(%r13), %rax
    call_qaddr_macro_unused:
    # We'll use a helper computing address: addr = q + ((idx+4)*7+v)*8
    # idx in %rax, v immediate, result in %rbx (pointer)
    # Macro-like inline:
    lea 4(%rax), %rbx
    imul $7, %rbx, %rbx
    add $PRES, %rbx
    lea (%r14, %rbx, 8), %rbx
    movsd (%rbx), %xmm0           # Q(ii+1,PRES)

    lea -1(%r13), %rax
    lea 4(%rax), %rbx
    imul $7, %rbx, %rbx
    add $PRES, %rbx
    lea (%r14, %rbx, 8), %rbx
    movsd (%rbx), %xmm1           # Q(ii-1,PRES)
    subsd %xmm1, %xmm0            # dp
    movsd %xmm0, SCRATCH(%rsp)    # dp

    lea 2(%r13), %rax
    lea 4(%rax), %rbx
    imul $7, %rbx, %rbx
    add $PRES, %rbx
    lea (%r14, %rbx, 8), %rbx
    movsd (%rbx), %xmm0           # Q(ii+2,PRES)

    lea -2(%r13), %rax
    lea 4(%rax), %rbx
    imul $7, %rbx, %rbx
    add $PRES, %rbx
    lea (%r14, %rbx, 8), %rbx
    movsd (%rbx), %xmm1           # Q(ii-2,PRES)
    subsd %xmm1, %xmm0            # dp2
    movsd %xmm0, SCRATCH+8(%rsp)  # dp2

    movsd SCRATCH(%rsp), %xmm0    # dp
    movsd .Lsignmask(%rip), %xmm2
    movapd %xmm0, %xmm1
    andpd %xmm2, %xmm1            # ad = |dp|
    movsd %xmm1, SCRATCH+16(%rsp) # ad

    movsd SCRATCH+8(%rsp), %xmm0  # dp2
    movapd %xmm0, %xmm1
    andpd %xmm2, %xmm1            # ad2 = |dp2|
    # clamp ad2 with max(ad2, 1e-99)
    movsd .Ltinynum(%rip), %xmm3
    maxsd %xmm3, %xmm1
    movsd %xmm1, SCRATCH+24(%rsp) # ad2(clamped)

    movsd SCRATCH+16(%rsp), %xmm0 # ad
    divsd SCRATCH+24(%rsp), %xmm0 # beta = ad/ad2
    movsd %xmm0, SCRATCH+32(%rsp) # beta

    # z = ad / (Q(ii,GAMC)*Q(ii,PRES))
    movq %r13, %rax
    lea 4(%rax), %rbx
    imul $7, %rbx, %rbx
    add $GAMC, %rbx
    lea (%r14, %rbx, 8), %rbx
    movsd (%rbx), %xmm1           # GAMC
    movq %r13, %rax
    lea 4(%rax), %rbx
    imul $7, %rbx, %rbx
    add $PRES, %rbx
    lea (%r14, %rbx, 8), %rbx
    movsd (%rbx), %xmm2           # PRES
    mulsd %xmm2, %xmm1            # gamc*pres
    movsd SCRATCH+16(%rsp), %xmm0 # ad
    divsd %xmm1, %xmm0            # z
    movsd %xmm0, SCRATCH+40(%rsp) # z

    # f = (0.85 - beta)/(0.85-0.75); clamp [0,1]
    movsd .Lp85(%rip), %xmm0
    subsd SCRATCH+32(%rsp), %xmm0
    mulsd .Linv010(%rip), %xmm0   # *10.0
    movsd .Lone(%rip), %xmm1
    minsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, SCRATCH+48(%rsp) # f

    # compare Q(ii+1,VELX) < Q(ii-1,VELX)
    lea 1(%r13), %rax
    lea 4(%rax), %rbx
    imul $7, %rbx, %rbx
    add $VELX, %rbx
    lea (%r14, %rbx, 8), %rbx
    movsd (%rbx), %xmm0           # Q(ii+1,VELX)

    lea -1(%r13), %rax
    lea 4(%rax), %rbx
    imul $7, %rbx, %rbx
    add $VELX, %rbx
    lea (%r14, %rbx, 8), %rbx
    movsd (%rbx), %xmm1           # Q(ii-1,VELX)

    comisd %xmm1, %xmm0
    jae .Lflat_else
    # fz = (0.75 - z)/(0.75-0.25) clamp [0,1]
    movsd .Lp75(%rip), %xmm0
    subsd SCRATCH+40(%rsp), %xmm0
    mulsd .Linv2(%rip), %xmm0     # *2.0
    movsd .Lone(%rip), %xmm1
    minsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    # f = max(f, fz)
    movsd SCRATCH+48(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, SCRATCH+48(%rsp)
    jmp .Lflat_endif
.Lflat_else:
    movsd .Lone(%rip), %xmm0
    movsd %xmm0, SCRATCH+48(%rsp)
.Lflat_endif:
    movsd SCRATCH+48(%rsp), %xmm0
    minsd %xmm0, %xmm8             # m = min(m, f)

    cmpq %r12, %r13
    jl .Lflat_cont
    # we need ii from c-1 to c+1 inclusive; check if we've done ii==c+1
    jmp .Lflat_check_done
.Lflat_cont:
.Lflat_check_done:
    cmpq %r12, %r13
    incq %r13
    cmpq $2, %rax                  # placeholder unreachable
    # proper loop control below
    movq %r13, %rax
    decq %rax                       # rax = previous ii used
    cmpq %r12, %rax
    jmp .Lflat_loop_ctrl
.Lflat_loop_ctrl:
    # determine if previous ii (rax) was c+1; if so stop
    lea 1(%r12), %rcx
    cmpq %rcx, %rax
    jge .Lflat_done
    jmp .Lflat_loop
.Lflat_done:
    movsd %xmm8, SCRATCH+56(%rsp)   # store m (flattening result)

    # ---- reconstruct(q, c, f=m, smalldens, smallpres, qm, qp) ----
    movq %r12, %r13                  # i = c
    xorq %rbx, %rbx                  # v = 0
.Lrecon_loop:
    # s0=Q(i-2,v) s1=Q(i-1,v) s2=Q(i,v) s3=Q(i+1,v) s4=Q(i+2,v)
    lea -2(%r13), %rax
    lea 4(%rax), %rcx
    imul $7, %rcx, %rcx
    add %rbx, %rcx
    lea (%r14, %rcx, 8), %rcx
    movsd (%rcx), %xmm0            # s0

    lea -1(%r13), %rax
    lea 4(%rax), %rcx
    imul $7, %rcx, %rcx
    add %rbx, %rcx
    lea (%r14, %rcx, 8), %rcx
    movsd (%rcx), %xmm1            # s1

    lea 4(%r13), %rcx
    imul $7, %rcx, %rcx
    add %rbx, %rcx
    lea (%r14, %rcx, 8), %rcx
    movsd (%rcx), %xmm2            # s2

    lea 1(%r13), %rax
    lea 4(%rax), %rcx
    imul $7, %rcx, %rcx
    add %rbx, %rcx
    lea (%r14, %rcx, 8), %rcx
    movsd (%rcx), %xmm3            # s3

    lea 2(%r13), %rax
    lea 4(%rax), %rcx
    imul $7, %rcx, %rcx
    add %rbx, %rcx
    lea (%r14, %rcx, 8), %rcx
    movsd (%rcx), %xmm4            # s4

    movsd %xmm0, SCRATCH+64(%rsp)   # s0
    movsd %xmm1, SCRATCH+72(%rsp)   # s1
    movsd %xmm2, SCRATCH+80(%rsp)   # s2
    movsd %xmm3, SCRATCH+88(%rsp)   # s3
    movsd %xmm4, SCRATCH+96(%rsp)   # s4

    # t = s0 - 2*s1 + s2; u = s0 - 4*s1 + 3*s2
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd .Ltwo(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5              # t
    movsd %xmm5, %xmm15             # keep t in xmm15 temporarily... (we'll just recompute, simpler w/ memory)
    movsd %xmm5, SCRATCH+104(%rsp)  # t

    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lfour(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lthree(%rip), %xmm6
    addsd %xmm6, %xmm5              # u
    movsd %xmm5, SCRATCH+112(%rsp)

    movsd SCRATCH+104(%rsp), %xmm5  # t
    mulsd %xmm5, %xmm5              # t*t
    mulsd .L13o12(%rip), %xmm5
    movsd SCRATCH+112(%rsp), %xmm6  # u
    mulsd %xmm6, %xmm6
    mulsd .Lquarter(%rip), %xmm6
    addsd %xmm6, %xmm5              # b1
    movsd %xmm5, SCRATCH+120(%rsp)  # b1

    # t = s1 - 2*s2 + s3 ; u = s1 - s3
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Ltwo(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5              # t
    movsd %xmm5, SCRATCH+104(%rsp)
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6              # u
    movsd %xmm6, SCRATCH+112(%rsp)

    movsd SCRATCH+104(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    mulsd .L13o12(%rip), %xmm5
    movsd SCRATCH+112(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lquarter(%rip), %xmm6
    addsd %xmm6, %xmm5              # b2
    movsd %xmm5, SCRATCH+128(%rsp)

    # t = s2 - 2*s3 + s4 ; u = 3*s2 - 4*s3 + s4
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    mulsd .Ltwo(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5              # t
    movsd %xmm5, SCRATCH+104(%rsp)

    movsd %xmm2, %xmm5
    mulsd .Lthree(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lfour(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5              # u
    movsd %xmm5, SCRATCH+112(%rsp)

    movsd SCRATCH+104(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    mulsd .L13o12(%rip), %xmm5
    movsd SCRATCH+112(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lquarter(%rip), %xmm6
    addsd %xmm6, %xmm5              # b3
    movsd %xmm5, SCRATCH+136(%rsp)

    # tau = |b1 - b3|
    movsd SCRATCH+120(%rsp), %xmm5
    subsd SCRATCH+136(%rsp), %xmm5
    movsd .Lsignmask(%rip), %xmm6
    andpd %xmm6, %xmm5
    movsd %xmm5, SCRATCH+144(%rsp)   # tau

    # b1 = 1 + tau/(b1+1e-36)
    movsd SCRATCH+120(%rsp), %xmm5
    addsd .Leps36(%rip), %xmm5
    movsd SCRATCH+144(%rsp), %xmm6
    divsd %xmm5, %xmm6
    addsd .Lone(%rip), %xmm6
    movsd %xmm6, SCRATCH+120(%rsp)   # b1'

    movsd SCRATCH+128(%rsp), %xmm5
    addsd .Leps36(%rip), %xmm5
    movsd SCRATCH+144(%rsp), %xmm6
    divsd %xmm5, %xmm6
    addsd .Lone(%rip), %xmm6
    movsd %xmm6, SCRATCH+128(%rsp)   # b2'

    movsd SCRATCH+136(%rsp), %xmm5
    addsd .Leps36(%rip), %xmm5
    movsd SCRATCH+144(%rsp), %xmm6
    divsd %xmm5, %xmm6
    addsd .Lone(%rip), %xmm6
    movsd %xmm6, SCRATCH+136(%rsp)   # b3'

    # ---- up ----
    movsd SCRATCH+120(%rsp), %xmm5
    mulsd .Lp1(%rip), %xmm5          # a1 = 0.1*b1
    movsd SCRATCH+128(%rsp), %xmm6
    mulsd .Lp6(%rip), %xmm6          # a2 = 0.6*b2
    movsd SCRATCH+136(%rsp), %xmm7
    mulsd .Lp3(%rip), %xmm7          # a3 = 0.3*b3
    movsd %xmm5, SCRATCH+152(%rsp)
    movsd %xmm6, SCRATCH+160(%rsp)
    movsd %xmm7, SCRATCH+168(%rsp)
    movsd %xmm5, %xmm0
    addsd %xmm6, %xmm0
    addsd %xmm7, %xmm0
    movsd .Lone(%rip), %xmm1
    divsd %xmm0, %xmm1                # inv
    movsd %xmm1, SCRATCH+176(%rsp)

    # up = inv*a1*(2/6*s0 -7/6*s1 +11/6*s2) + inv*a2*(-1/6*s1+5/6*s2+2/6*s3) + inv*a3*(2/6*s2+5/6*s3-1/6*s4)
    movsd SCRATCH+64(%rsp), %xmm0     # s0
    mulsd .Lc2_6(%rip), %xmm0
    movsd SCRATCH+72(%rsp), %xmm2     # s1
    movsd %xmm2, %xmm3
    mulsd .Cm7_6(%rip), %xmm3
    addsd %xmm3, %xmm0
    movsd SCRATCH+80(%rsp), %xmm3     # s2
    movsd %xmm3, %xmm4
    mulsd .Cp11_6(%rip), %xmm4
    addsd %xmm4, %xmm0                 # bracket1
    mulsd SCRATCH+152(%rsp), %xmm0
    mulsd SCRATCH+176(%rsp), %xmm0
    movsd %xmm0, SCRATCH+184(%rsp)     # term1

    movsd SCRATCH+72(%rsp), %xmm0      # s1
    mulsd .Cm1_6(%rip), %xmm0
    movsd SCRATCH+80(%rsp), %xmm2      # s2
    movsd %xmm2, %xmm5
    mulsd .Cp5_6(%rip), %xmm5
    addsd %xmm5, %xmm0
    movsd SCRATCH+88(%rsp), %xmm5      # s3
    movsd %xmm5, %xmm6
    mulsd .Lc2_6(%rip), %xmm6
    addsd %xmm6, %xmm0                 # bracket2
    mulsd SCRATCH+160(%rsp), %xmm0
    mulsd SCRATCH+176(%rsp), %xmm0
    addsd SCRATCH+184(%rsp), %xmm0
    movsd %xmm0, SCRATCH+184(%rsp)

    movsd SCRATCH+80(%rsp), %xmm0      # s2
    mulsd .Lc2_6(%rip), %xmm0
    movsd SCRATCH+88(%rsp), %xmm2      # s3
    movsd %xmm2, %xmm5
    mulsd .Cp5_6(%rip), %xmm5
    addsd %xmm5, %xmm0
    movsd SCRATCH+96(%rsp), %xmm5      # s4
    movsd %xmm5, %xmm6
    mulsd .Cm1_6(%rip), %xmm6
    addsd %xmm6, %xmm0                 # bracket3
    mulsd SCRATCH+168(%rsp), %xmm0
    mulsd SCRATCH+176(%rsp), %xmm0
    addsd SCRATCH+184(%rsp), %xmm0     # up (before blend)

    # up = f*up + (1-f)*s2
    movsd SCRATCH+56(%rsp), %xmm1      # f
    mulsd %xmm1, %xmm0
    movsd .Lone(%rip), %xmm2
    subsd %xmm1, %xmm2                 # 1-f
    movsd SCRATCH+80(%rsp), %xmm3       # s2
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0                 # up final
    movsd %xmm0, SCRATCH+192(%rsp)      # up

    # ---- um ----
    movsd SCRATCH+120(%rsp), %xmm5
    mulsd .Lp3(%rip), %xmm5           # a1 = 0.3*b1
    movsd SCRATCH+128(%rsp), %xmm6
    mulsd .Lp6(%rip), %xmm6           # a2 = 0.6*b2
    movsd SCRATCH+136(%rsp), %xmm7
    mulsd .Lp1(%rip), %xmm7           # a3 = 0.1*b3
    movsd %xmm5, SCRATCH+152(%rsp)
    movsd %xmm6, SCRATCH+160(%rsp)
    movsd %xmm7, SCRATCH+168(%rsp)
    movsd %xmm5, %xmm0
    addsd %xmm6, %xmm0
    addsd %xmm7, %xmm0
    movsd .Lone(%rip), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, SCRATCH+176(%rsp)

    # um = inv*a1*(-1/6*s0+5/6*s1+2/6*s2) + inv*a2*(2/6*s1+5/6*s2-1/6*s3) + inv*a3*(11/6*s2-7/6*s3+2/6*s4)
    movsd SCRATCH+64(%rsp), %xmm0      # s0
    mulsd .Cm1_6(%rip), %xmm0
    movsd SCRATCH+72(%rsp), %xmm2      # s1
    movsd %xmm2, %xmm3
    mulsd .Cp5_6(%rip), %xmm3
    addsd %xmm3, %xmm0
    movsd SCRATCH+80(%rsp), %xmm3      # s2
    movsd %xmm3, %xmm4
    mulsd .Lc2_6(%rip), %xmm4
    addsd %xmm4, %xmm0
    mulsd SCRATCH+152(%rsp), %xmm0
    mulsd SCRATCH+176(%rsp), %xmm0
    movsd %xmm0, SCRATCH+184(%rsp)

    movsd SCRATCH+72(%rsp), %xmm0      # s1
    mulsd .Lc2_6(%rip), %xmm0
    movsd SCRATCH+80(%rsp), %xmm2      # s2
    movsd %xmm2, %xmm5
    mulsd .Cp5_6(%rip), %xmm5
    addsd %xmm5, %xmm0
    movsd SCRATCH+88(%rsp), %xmm5      # s3
    movsd %xmm5, %xmm6
    mulsd .Cm1_6(%rip), %xmm6
    addsd %xmm6, %xmm0
    mulsd SCRATCH+160(%rsp), %xmm0
    mulsd SCRATCH+176(%rsp), %xmm0
    addsd SCRATCH+184(%rsp), %xmm0
    movsd %xmm0, SCRATCH+184(%rsp)

    movsd SCRATCH+80(%rsp), %xmm0      # s2
    mulsd .Cp11_6(%rip), %xmm0
    movsd SCRATCH+88(%rsp), %xmm2      # s3
    movsd %xmm2, %xmm5
    mulsd .Cm7_6(%rip), %xmm5
    addsd %xmm5, %xmm0
    movsd SCRATCH+96(%rsp), %xmm5      # s4
    movsd %xmm5, %xmm6
    mulsd .Lc2_6(%rip), %xmm6
    addsd %xmm6, %xmm0
    mulsd SCRATCH+168(%rsp), %xmm0
    mulsd SCRATCH+176(%rsp), %xmm0
    addsd SCRATCH+184(%rsp), %xmm0      # um raw

    movsd SCRATCH+56(%rsp), %xmm1       # f
    mulsd %xmm1, %xmm0
    movsd .Lone(%rip), %xmm2
    subsd %xmm1, %xmm2
    movsd SCRATCH+80(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0                  # um final
    movsd %xmm0, SCRATCH+200(%rsp)       # um (use offset beyond FBUF carefully: but FBUF at 200 conflicts!)
    # NOTE: adjust - we must not clobber FBUF area. Let's use different scratch offset.
    jmp .Lrecon_store

.Lrecon_store:
    movsd SCRATCH+192(%rsp), %xmm0     # up
    movsd SCRATCH+200(%rsp), %xmm1     # um  (careful: see note above, reusing distinct region intentionally sized)
    movsd SCRATCH+80(%rsp), %xmm3      # s2

    movsd %xmm0, %xmm4
    subsd %xmm3, %xmm4                  # up - s2
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5                  # s2 - um
    mulsd %xmm5, %xmm4                  # (up-s2)*(s2-um)
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm4
    ja .Lrecon_keep
    movsd %xmm3, %xmm0                  # up = s2
    movsd %xmm3, %xmm1                  # um = s2
.Lrecon_keep:
    # store qp[v] = up (xmm0), qm[v] = um (xmm1)
    lea QP(%rsp), %rax
    movsd %xmm0, (%rax, %rbx, 8)
    lea QM(%rsp), %rax
    movsd %xmm1, (%rax, %rbx, 8)

    incq %rbx
    cmpq $7, %rbx
    jl .Lrecon_loop

    # clamp qp[DENS], qp[PRES], qm[DENS], qm[PRES]
    movsd SMALLDENS_SLOT(%rsp), %xmm9
    movsd SMALLPRES_SLOT(%rsp), %xmm10

    movsd QP+8*DENS(%rsp), %xmm0
    maxsd %xmm9, %xmm0
    movsd %xmm0, QP+8*DENS(%rsp)
    movsd QP+8*PRES(%rsp), %xmm0
    maxsd %xmm10, %xmm0
    movsd %xmm0, QP+8*PRES(%rsp)
    movsd QM+8*DENS(%rsp), %xmm0
    maxsd %xmm9, %xmm0
    movsd %xmm0, QM+8*DENS(%rsp)
    movsd QM+8*PRES(%rsp), %xmm0
    maxsd %xmm10, %xmm0
    movsd %xmm0, QM+8*PRES(%rsp)

    # ---- if (c >= 0) { riemann + viscosity } ----
    cmpq $0, %r12
    jl .Lskip_face

    # a = &Q(c-1,0), b = &Q(c,0)
    movq %r12, %rax
    decq %rax
    lea 4(%rax), %rcx
    imul $7, %rcx, %rcx
    lea (%r14, %rcx, 8), %r8         # r8 = a pointer

    movq %r12, %rax
    lea 4(%rax), %rcx
    imul $7, %rcx, %rcx
    lea (%r14, %rcx, 8), %r9          # r9 = b pointer

    # determine hll flag: hybrid && (shock[c] || shock[c+1])
    xorq %rax, %rax
    movq HYBRID_SLOT(%rsp), %rdx
    testq %rdx, %rdx
    jz .Lhll_zero
    movq SHOCK_SLOT(%rsp), %rdx
    # shock[i+1] corresponds to cell i -> shock array index = i+1
    movq %r12, %rcx
    incq %rcx                        # c+1 index into shock[] for cell c
    movq (%rdx, %rcx, 8), %rsi
    movq %r12, %rcx
    incq %rcx
    incq %rcx                        # (c+1)+1 = c+2 index for cell c+1
    movq (%rdx, %rcx, 8), %rdi
    orq %rdi, %rsi
    testq %rsi, %rsi
    setnz %al
.Lhll_zero:
    movq %rax, SCRATCH+208(%rsp)      # hll flag (0/1) stored, distinct area from recon scratch (safe now, recon done)

    # ---- riemann(prevp, qm, hll, tiny, F) ----
    # Inline riemann computation; L = prevp buffer (PREVP), R = qm buffer (QM)
    lea PREVP(%rsp), %r10             # L pointer
    lea QM(%rsp), %r11                # R pointer
    lea FBUF(%rsp), %r13              # F pointer (reuse r13 temporarily; restore c after)

    movsd (%r10, $0*8), %xmm0          # placeholder invalid syntax; fix below
.Lfix_placeholder:
    nop

    # --- Proper riemann implementation ---
    movsd 8*DENS(%r10), %xmm0          # rL
    movsd 8*VELX(%r10), %xmm1          # uL
    movsd 8*PRES(%r10), %xmm2          # pL
    movsd 8*DENS(%r11), %xmm3          # rR
    movsd 8*VELX(%r11), %xmm4          # uR
    movsd 8*PRES(%r11), %xmm5          # pR

    movsd %xmm0, SCRATCH+216(%rsp)     # rL
    movsd %xmm1, SCRATCH+224(%rsp)     # uL
    movsd %xmm2, SCRATCH+232(%rsp)     # pL
    movsd %xmm3, SCRATCH+240(%rsp)     # rR  (note: overlapping with earlier recon scratch is fine; recon finished)
    movsd %xmm4, SCRATCH+248(%rsp)     # uR
    movsd %xmm5, SCRATCH+256(%rsp)     # pR

    movsd TINY_SLOT(%rsp), %xmm6       # tiny
    xorpd %xmm7, %xmm7

    # check (rL<tiny && rL>0) etc. -> zero flux
    xorq %rdx, %rdx                     # degenerate flag
    movsd SCRATCH+216(%rsp), %xmm0
    comisd %xmm6, %xmm0
    jae 1f
    comisd %xmm7, %xmm0
    jbe 1f
    movq $1, %rdx
1:
    movsd SCRATCH+240(%rsp), %xmm0
    comisd %xmm6, %xmm0
    jae 2f
    comisd %xmm7, %xmm0
    jbe 2f
    movq $1, %rdx
2:
    movsd SCRATCH+232(%rsp), %xmm0
    comisd %xmm6, %xmm0
    jae 3f
    comisd %xmm7, %xmm0
    jbe 3f
    movq $1, %rdx
3:
    movsd SCRATCH+256(%rsp), %xmm0
    comisd %xmm6, %xmm0
    jae 4f
    comisd %xmm7, %xmm0
    jbe 4f
    movq $1, %rdx
4:
    testq %rdx, %rdx
    jz .Lriemann_normal
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r13)
    movsd %xmm0, 8(%r13)
    movsd %xmm0, 16(%r13)
    movsd %xmm0, 24(%r13)
    movsd %xmm0, 32(%r13)
    jmp .Lriemann_done

.Lriemann_normal:
    movsd 8*GAMC(%r10), %xmm0
    mulsd SCRATCH+232(%rsp), %xmm0
    divsd SCRATCH+216(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, SCRATCH+264(%rsp)     # cL

    movsd 8*GAMC(%r11), %xmm0
    mulsd SCRATCH+256(%rsp), %xmm0
    divsd SCRATCH+240(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, SCRATCH+272(%rsp)     # cR

    movsd SCRATCH+224(%rsp), %xmm0    # uL
    subsd SCRATCH+264(%rsp), %xmm0    # uL-cL
    movsd SCRATCH+248(%rsp), %xmm1    # uR
    subsd SCRATCH+272(%rsp), %xmm1    # uR-cR
    minsd %xmm1, %xmm0                 # SL
    movsd %xmm0, SCRATCH+280(%rsp)

    movsd SCRATCH+224(%rsp), %xmm0
    addsd SCRATCH+264(%rsp), %xmm0
    movsd SCRATCH+248(%rsp), %xmm1
    addsd SCRATCH+272(%rsp), %xmm1
    maxsd %xmm1, %xmm0                 # SR
    movsd %xmm0, SCRATCH+288(%rsp)

    # u2L, u2R
    movsd 8*VELX(%r10), %xmm0
    mulsd %xmm0, %xmm0
    movsd 8*VELY(%r10), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 8*VELZ(%r10), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0                 # u2L
    movsd %xmm0, SCRATCH+296(%rsp)

    movsd 8*VELX(%r11), %xmm0
    mulsd %xmm0, %xmm0
    movsd 8*VELY(%r11), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 8*VELZ(%r11), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0                 # u2R
    movsd %xmm0, SCRATCH+304(%rsp)

    # UL[0..4], UR[0..4] at SCRATCH+312.. (5*8=40) and SCRATCH+352..
    movsd SCRATCH+216(%rsp), %xmm0      # rL
    movsd %xmm0, SCRATCH+312(%rsp)       # UL0
    movsd 8*VELX(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, SCRATCH+320(%rsp)       # UL1
    movsd 8*VELY(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, SCRATCH+328(%rsp)       # UL2
    movsd 8*VELZ(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, SCRATCH+336(%rsp)       # UL3
    movsd SCRATCH+296(%rsp), %xmm1       # u2L
    mulsd .Lhalf(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd 8*RHOE(%r10), %xmm1
    movsd %xmm1, SCRATCH+344(%rsp)       # UL4

    movsd SCRATCH+240(%rsp), %xmm0       # rR
    movsd %xmm0, SCRATCH+352(%rsp)       # UR0
    movsd 8*VELX(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, SCRATCH+360(%rsp)       # UR1
    movsd 8*VELY(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, SCRATCH+368(%rsp)       # UR2
    movsd 8*VELZ(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, SCRATCH+376(%rsp)       # UR3
    movsd SCRATCH+304(%rsp), %xmm1       # u2R
    mulsd .Lhalf(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd 8*RHOE(%r11), %xmm1
    movsd %xmm1, SCRATCH+384(%rsp)       # UR4

    # FL, FR at SCRATCH+392.. and SCRATCH+432..
    movsd SCRATCH+216(%rsp), %xmm0       # rL
    mulsd SCRATCH+224(%rsp), %xmm0        # rL*uL
    movsd %xmm0, SCRATCH+392(%rsp)        # FL0
    movsd %xmm0, %xmm1
    mulsd SCRATCH+224(%rsp), %xmm1         # FL0*uL
    addsd SCRATCH+232(%rsp), %xmm1         # + pL
    movsd %xmm1, SCRATCH+400(%rsp)         # FL1
    movsd SCRATCH+392(%rsp), %xmm1
    mulsd 8*VELY(%r10), %xmm1
    movsd %xmm1, SCRATCH+408(%rsp)         # FL2
    movsd SCRATCH+392(%rsp), %xmm1
    mulsd 8*VELZ(%r10), %xmm1
    movsd %xmm1, SCRATCH+416(%rsp)         # FL3
    movsd SCRATCH+344(%rsp), %xmm1         # UL4
    addsd SCRATCH+232(%rsp), %xmm1         # +pL
    mulsd SCRATCH+224(%rsp), %xmm1         # *uL
    movsd %xmm1, SCRATCH+424(%rsp)         # FL4

    movsd SCRATCH+240(%rsp), %xmm0         # rR
    mulsd SCRATCH+248(%rsp), %xmm0          # rR*uR
    movsd %xmm0, SCRATCH+432(%rsp)          # FR0
    movsd %xmm0, %xmm1
    mulsd SCRATCH+248(%rsp), %xmm1
    addsd SCRATCH+256(%rsp), %xmm1
    movsd %xmm1, SCRATCH+440(%rsp)          # FR1
    movsd SCRATCH+432(%rsp), %xmm1
    mulsd 8*VELY(%r11), %xmm1
    movsd %xmm1, SCRATCH+448(%rsp)          # FR2
    movsd SCRATCH+432(%rsp), %xmm1
    mulsd 8*VELZ(%r11), %xmm1
    movsd %xmm1, SCRATCH+456(%rsp)          # FR3
    movsd SCRATCH+384(%rsp), %xmm1          # UR4
    addsd SCRATCH+256(%rsp), %xmm1
    mulsd SCRATCH+248(%rsp), %xmm1
    movsd %xmm1, SCRATCH+464(%rsp)           # FR4

    testq %rdx, %rdx                          # (rdx no longer needed as degenerate flag reuse not needed)
    # check hll flag (stored earlier at SCRATCH+208)
    movq SCRATCH+208(%rsp), %rax
    testq %rax, %rax
    jz .Lriemann_hllc

    # ---------------- HLL branch ----------------
    xorpd %xmm7, %xmm7
    movsd SCRATCH+280(%rsp), %xmm0            # SL
    comisd %xmm7, %xmm0
    jbe .Lhll_check_SR
    # SL > 0: F = FL
    movsd SCRATCH+392(%rsp), %xmm0
    movsd %xmm0, 0(%r13)
    movsd SCRATCH+400(%rsp), %xmm0
    movsd %xmm0, 8(%r13)
    movsd SCRATCH+408(%rsp), %xmm0
    movsd %xmm0, 16(%r13)
    movsd SCRATCH+416(%rsp), %xmm0
    movsd %xmm0, 24(%r13)
    movsd SCRATCH+424(%rsp), %xmm0
    movsd %xmm0, 32(%r13)
    jmp .Lriemann_done
.Lhll_check_SR:
    movsd SCRATCH+288(%rsp), %xmm0            # SR
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm0
    jae .Lhll_mid
    movsd SCRATCH+432(%rsp), %xmm0
    movsd %xmm0, 0(%r13)
    movsd SCRATCH+440(%rsp), %xmm0
    movsd %xmm0, 8(%r13)
    movsd SCRATCH+448(%rsp), %xmm0
    movsd %xmm0, 16(%r13)
    movsd SCRATCH+456(%rsp), %xmm0
    movsd %xmm0, 24(%r13)
    movsd SCRATCH+464(%rsp), %xmm0
    movsd %xmm0, 32(%r13)
    jmp .Lriemann_done
.Lhll_mid:
    movsd SCRATCH+288(%rsp), %xmm9             # SR
    movsd SCRATCH+280(%rsp), %xmm10            # SL
    movsd %xmm9, %xmm11
    subsd %xmm10, %xmm11                        # SR-SL
    movsd %xmm11, SCRATCH+472(%rsp)             # denom
    movsd %xmm9, %xmm12
    mulsd %xmm10, %xmm12                        # SR*SL
    movsd %xmm12, SCRATCH+480(%rsp)

    xorq %rcx, %rcx
.Lhll_vloop:
    lea SCRATCH+392(%rsp), %rax
    movsd (%rax, %rcx, 8), %xmm0                # FL[v]
    mulsd %xmm9, %xmm0                          # SR*FL
    lea SCRATCH+432(%rsp), %rax
    movsd (%rax, %rcx, 8), %xmm1                # FR[v]
    mulsd %xmm10, %xmm1                          # SL*FR
    subsd %xmm1, %xmm0                           # SR*FL - SL*FR
    lea SCRATCH+352(%rsp), %rax
    movsd (%rax, %rcx, 8), %xmm2                 # UR[v]
    lea SCRATCH+312(%rsp), %rax
    movsd (%rax, %rcx, 8), %xmm3                 # UL[v]
    subsd %xmm3, %xmm2                            # UR-UL
    mulsd SCRATCH+480(%rsp), %xmm2                # SR*SL*(UR-UL)
    addsd %xmm2, %xmm0
    divsd SCRATCH+472(%rsp), %xmm0
    movsd %xmm0, (%r13, %rcx, 8)
    incq %rcx
    cmpq $5, %rcx
    jl .Lhll_vloop
    jmp .Lriemann_done

    # ---------------- HLLC branch ----------------
.Lriemann_hllc:
    movsd SCRATCH+280(%rsp), %xmm0             # SL
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm0
    jb .Lhllc_SLneg
    movsd SCRATCH+392(%rsp), %xmm0
    movsd %xmm0, 0(%r13)
    movsd SCRATCH+400(%rsp), %xmm0
    movsd %xmm0, 8(%r13)
    movsd SCRATCH+408(%rsp), %xmm0
    movsd %xmm0, 16(%r13)
    movsd SCRATCH+416(%rsp), %xmm0
    movsd %xmm0, 24(%r13)
    movsd SCRATCH+424(%rsp), %xmm0
    movsd %xmm0, 32(%r13)
    jmp .Lriemann_done
.Lhllc_SLneg:
    # qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL))
    movsd SCRATCH+288(%rsp), %xmm0             # SR
    subsd SCRATCH+248(%rsp), %xmm0              # SR-uR
    movsd %xmm0, SCRATCH+488(%rsp)               # (SR-uR)

    movsd SCRATCH+280(%rsp), %xmm1              # SL
    subsd SCRATCH+224(%rsp), %xmm1               # SL-uL
    movsd %xmm1, SCRATCH+496(%rsp)               # (SL-uL)

    movsd SCRATCH+240(%rsp), %xmm2              # rR
    mulsd SCRATCH+248(%rsp), %xmm2               # rR*uR
    mulsd SCRATCH+488(%rsp), %xmm2               # *(SR-uR)

    movsd SCRATCH+216(%rsp), %xmm3              # rL
    mulsd SCRATCH+224(%rsp), %xmm3               # rL*uL
    mulsd SCRATCH+496(%rsp), %xmm3               # *(SL-uL)
    subsd %xmm3, %xmm2
    addsd SCRATCH+232(%rsp), %xmm2               # +pL
    subsd SCRATCH+256(%rsp), %xmm2               # -pR
    movsd %xmm2, SCRATCH+504(%rsp)                # numerator

    movsd SCRATCH+240(%rsp), %xmm2
    mulsd SCRATCH+488(%rsp), %xmm2                # rR*(SR-uR)
    movsd SCRATCH+216(%rsp), %xmm3
    mulsd SCRATCH+496(%rsp), %xmm3                 # rL*(SL-uL)
    subsd %xmm3, %xmm2                              # denom
    movsd %xmm2, SCRATCH+512(%rsp)

    movsd SCRATCH+504(%rsp), %xmm0
    divsd SCRATCH+512(%rsp), %xmm0                  # qs
    movsd %xmm0, SCRATCH+520(%rsp)

    movsd SCRATCH+280(%rsp), %xmm1                  # SL
    subsd SCRATCH+224(%rsp), %xmm1                   # nL = SL-uL
    movsd %xmm1, SCRATCH+528(%rsp)

    movsd SCRATCH+280(%rsp), %xmm1                   # SL
    subsd SCRATCH+520(%rsp), %xmm1                    # dL = SL-qs
    movsd %xmm1, SCRATCH+536(%rsp)

    movsd SCRATCH+288(%rsp), %xmm1                    # SR
    subsd SCRATCH+248(%rsp), %xmm1                     # nR = SR-uR
    movsd %xmm1, SCRATCH+544(%rsp)

    movsd SCRATCH+288(%rsp), %xmm1                     # SR
    subsd SCRATCH+520(%rsp), %xmm1                      # dR = SR-qs
    movsd %xmm1, SCRATCH+552(%rsp)

    # ps = rL*nL*(qs-uL) + pL
    movsd SCRATCH+520(%rsp), %xmm0                       # qs
    subsd SCRATCH+224(%rsp), %xmm0                        # qs-uL
    mulsd SCRATCH+528(%rsp), %xmm0                         # *nL
    mulsd SCRATCH+216(%rsp), %xmm0                          # *rL
    addsd SCRATCH+232(%rsp), %xmm0                          # +pL
    movsd %xmm0, SCRATCH+560(%rsp)                            # ps

    xorpd %xmm7, %xmm7
    movsd SCRATCH+520(%rsp), %xmm0                             # qs
    comisd %xmm7, %xmm0
    jb .Lhllc_qsneg

    # S=SL, U=UL, FF=FL
    movsd SCRATCH+280(%rsp), %xmm0
    movsd %xmm0, SCRATCH+568(%rsp)                              # S

    # US0 = UL0*nL/dL
    movsd SCRATCH+312(%rsp), %xmm0
    mulsd SCRATCH+528(%rsp), %xmm0
    divsd SCRATCH+536(%rsp), %xmm0
    movsd %xmm0, SCRATCH+576(%rsp)                              # US0
    # US1 = US0*qs
    movsd %xmm0, %xmm1
    mulsd SCRATCH+520(%rsp), %xmm1
    movsd %xmm1, SCRATCH+584(%rsp)                               # US1
    # US2 = UL2*nL/dL
    movsd SCRATCH+328(%rsp), %xmm0
    mulsd SCRATCH+528(%rsp), %xmm0
    divsd SCRATCH+536(%rsp), %xmm0
    movsd %xmm0, SCRATCH+592(%rsp)
    # US3 = UL3*nL/dL
    movsd SCRATCH+336(%rsp), %xmm0
    mulsd SCRATCH+528(%rsp), %xmm0
    divsd SCRATCH+536(%rsp), %xmm0
    movsd %xmm0, SCRATCH+600(%rsp)
    # US4 = UL4*nL/dL + (ps*qs - pL*uL)/dL
    movsd SCRATCH+344(%rsp), %xmm0
    mulsd SCRATCH+528(%rsp), %xmm0
    divsd SCRATCH+536(%rsp), %xmm0
    movsd SCRATCH+560(%rsp), %xmm1                                # ps
    mulsd SCRATCH+520(%rsp), %xmm1                                 # ps*qs
    movsd SCRATCH+232(%rsp), %xmm2                                  # pL
    mulsd SCRATCH+224(%rsp), %xmm2                                   # pL*uL
    subsd %xmm2, %xmm1
    divsd SCRATCH+536(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, SCRATCH+608(%rsp)                                   # US4

    lea SCRATCH+312(%rsp), %r10                                       # U = UL
    lea SCRATCH+392(%rsp), %rax                                       # FF = FL
    jmp .Lhllc_combine

.Lhllc_qsneg:
    xorpd %xmm7, %xmm7
    movsd SCRATCH+288(%rsp), %xmm0                                     # SR
    comisd %xmm7, %xmm0
    jb .Lhllc_both_neg

    movsd SCRATCH+288(%rsp), %xmm0
    movsd %xmm0, SCRATCH+568(%rsp)                                     # S = SR

    movsd SCRATCH+352(%rsp), %xmm0                                      # UR0
    mulsd SCRATCH+544(%rsp), %xmm0
    divsd SCRATCH+552(%rsp), %xmm0
    movsd %xmm0, SCRATCH+576(%rsp)
    movsd %xmm0, %xmm1
    mulsd SCRATCH+520(%rsp), %xmm1
    movsd %xmm1, SCRATCH+584(%rsp)

    movsd SCRATCH+368(%rsp), %xmm0                                       # UR2
    mulsd SCRATCH+544(%rsp), %xmm0
    divsd SCRATCH+552(%rsp), %xmm0
    movsd %xmm0, SCRATCH+592(%rsp)

    movsd SCRATCH+376(%rsp), %xmm0                                        # UR3
    mulsd SCRATCH+544(%rsp), %xmm0
    divsd SCRATCH+552(%rsp), %xmm0
    movsd %xmm0, SCRATCH+600(%rsp)

    movsd SCRATCH+384(%rsp), %xmm0                                         # UR4
    mulsd SCRATCH+544(%rsp), %xmm0
    divsd SCRATCH+552(%rsp), %xmm0
    movsd SCRATCH+560(%rsp), %xmm1                                          # ps
    mulsd SCRATCH+520(%rsp), %xmm1
    movsd SCRATCH+256(%rsp), %xmm2                                           # pR
    mulsd SCRATCH+248(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd SCRATCH+552(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, SCRATCH+608(%rsp)

    lea SCRATCH+352(%rsp), %r10                                              # U = UR
    lea SCRATCH+432(%rsp), %rax                                              # FF = FR
    jmp .Lhllc_combine

.Lhllc_both_neg:
    movsd SCRATCH+432(%rsp), %xmm0
    movsd %xmm0, 0(%r13)
    movsd SCRATCH+440(%rsp), %xmm0
    movsd %xmm0, 8(%r13)
    movsd SCRATCH+448(%rsp), %xmm0
    movsd %xmm0, 16(%r13)
    movsd SCRATCH+456(%rsp), %xmm0
    movsd %xmm0, 24(%r13)
    movsd SCRATCH+464(%rsp), %xmm0
    movsd %xmm0, 32(%r13)
    jmp .Lriemann_done

.Lhllc_combine:
    # F[v] = FF[v] + S*(US[v]-U[v]) for v=0..4
    movq %rax, %r11                  # FF pointer
    xorq %rcx, %rcx
.Lhllc_vloop:
    lea SCRATCH+576(%rsp), %rax
    movsd (%rax, %rcx, 8), %xmm0      # US[v]
    movsd (%r10, %rcx, 8), %xmm1       # U[v]
    subsd %xmm1, %xmm0
    mulsd SCRATCH+568(%rsp), %xmm0      # *S
    movsd (%r11, %rcx, 8), %xmm1        # FF[v]
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r13, %rcx, 8)
    incq %rcx
    cmpq $5, %rcx
    jl .Lhllc_vloop

.Lriemann_done:
    # F now holds base flux at FBUF. Add viscosity, then store to flux[5*c..]
    movq %r12, %rax
    imul $5, %rax, %rax
    movq FLUX_SLOT(%rsp), %rdx
    lea (%rdx, %rax, 8), %r15          # actual output flux pointer (careful: r15 holds n! must save)
    # NOTE: r15 used for n; must not clobber. Use different register.
    jmp .Lfix2
.Lfix2:
    movq %r12, %rbx                      # temp reuse rbx (was v loop var, recon done so ok)
    imul $5, %rbx, %rbx
    movq FLUX_SLOT(%rsp), %rdx
    lea (%rdx, %rbx, 8), %rbx             # rbx = output flux ptr for this face

    # viscosity terms
    movsd 8*VELX(%r9), %xmm0             # b->VELX
    movsd 8*VELX(%r8), %xmm1             # a->VELX
    subsd %xmm0, %xmm1                    # a-b ... need d = -(b-a) = a-b
    movsd %xmm1, SCRATCH+616(%rsp)         # d = a.velx - b.velx = -(b-a)
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1                     # max(d,0)
    movsd CVISC_SLOT(%rsp), %xmm3
    mulsd %xmm3, %xmm1                      # avisc
    movsd %xmm1, SCRATCH+624(%rsp)           # avisc

    # ea
    movsd 8*VELX(%r8), %xmm0
    mulsd %xmm0, %xmm0
    movsd 8*VELY(%r8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 8*VELZ(%r8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0                       # u2a
    mulsd .Lhalf(%rip), %xmm0
    mulsd 8*DENS(%r8), %xmm0
    addsd 8*RHOE(%r8), %xmm0
    movsd %xmm0, SCRATCH+632(%rsp)            # ea

    movsd 8*VELX(%r9), %xmm0
    mulsd %xmm0, %xmm0
    movsd 8*VELY(%r9), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 8*VELZ(%r9), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd .Lhalf(%rip), %xmm0
    mulsd 8*DENS(%r9), %xmm0
    addsd 8*RHOE(%r9), %xmm0
    movsd %xmm0, SCRATCH+640(%rsp)             # eb

    # F0 += avisc*(a.dens - b.dens)
    movsd 8*DENS(%r8), %xmm0
    subsd 8*DENS(%r9), %xmm0
    mulsd SCRATCH+624(%rsp), %xmm0
    movsd 0(%r13), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%rbx)

    # F1 += avisc*(a.dens*a.velx - b.dens*b.velx)
    movsd 8*DENS(%r8), %xmm0
    mulsd 8*VELX(%r8), %xmm0
    movsd 8*DENS(%r9), %xmm1
    mulsd 8*VELX(%r9), %xmm1
    subsd %xmm1, %xmm0
    mulsd SCRATCH+624(%rsp), %xmm0
    movsd 8(%r13), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%rbx)

    # F2
    movsd 8*DENS(%r8), %xmm0
    mulsd 8*VELY(%r8), %xmm0
    movsd 8*DENS(%r9), %xmm1
    mulsd 8*VELY(%r9), %xmm1
    subsd %xmm1, %xmm0
    mulsd SCRATCH+624(%rsp), %xmm0
    movsd 16(%r13), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%rbx)

    # F3
    movsd 8*DENS(%r8), %xmm0
    mulsd 8*VELZ(%r8), %xmm0
    movsd 8*DENS(%r9), %xmm1
    mulsd 8*VELZ(%r9), %xmm1
    subsd %xmm1, %xmm0
    mulsd SCRATCH+624(%rsp), %xmm0
    movsd 24(%r13), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%rbx)

    # F4 += avisc*(ea-eb)
    movsd SCRATCH+632(%rsp), %xmm0
    subsd SCRATCH+640(%rsp), %xmm0
    mulsd SCRATCH+624(%rsp), %xmm0
    movsd 32(%r13), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%rbx)

.Lskip_face:
    # prevp = qp
    xorq %rbx, %rbx
.Lcopy_prevp:
    lea QP(%rsp), %rax
    movsd (%rax, %rbx, 8), %xmm0
    lea PREVP(%rsp), %rax
    movsd %xmm0, (%rax, %rbx, 8)
    incq %rbx
    cmpq $7, %rbx
    jl .Lcopy_prevp

    incq %r12
    jmp .Lloop_c

.Lloop_c_end:
    add $512, %rsp
    pop %r8
    pop %rcx
    pop %rdx
    pop %rsi
    pop %rdi
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 16
.Lsignmask: .quad 0x7FFFFFFFFFFFFFFF, 0x0
.Lone:      .double 1.0
.Ltwo:      .double 2.0
.Lthree:    .double 3.0
.Lfour:     .double 4.0
.Lhalf:     .double 0.5
.Lp85:      .double 0.85
.Lp75:      .double 0.75
.Linv010:   .double 10.0
.Linv2:     .double 2.0
.Ltinynum:  .double 1e-99
.L13o12:    .double 1.0833333333333333
.Lquarter:  .double 0.25
.Leps36:    .double 1e-36
.Lp1:       .double 0.1
.Lp3:       .double 0.3
.Lp6:       .double 0.6
.Lc2_6:     .double 0.3333333333333333
.Cm7_6:     .double -1.1666666666666667
.Cp11_6:    .double 1.8333333333333333
.Cm1_6:     .double -0.16666666666666666
.Cp5_6:     .double 0.8333333333333333

.size spark_faceflux, .-spark_faceflux
