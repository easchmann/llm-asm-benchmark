    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .section .text
    .globl spark_rkupdate
    .type spark_rkupdate,@function

# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                      double dt, double dx, double c1, double c2, double c3,
#                      double smalldens, double smalle)
#
# Integer args: n -> rdi, s0 -> rsi, s -> rdx, flux -> rcx
# FP args: dt -> xmm0, dx -> xmm1, c1 -> xmm2, c2 -> xmm3, c3 -> xmm4,
#          smalldens -> xmm5, smalle -> xmm6
#
# Invariants kept in registers through the whole loop:
#   xmm8  = c1
#   xmm9  = c2
#   xmm10 = scale = c3*dt/dx
#   xmm11 = smalldens
#   xmm12 = smalle
#   xmm13 = 0.5
#
# Pointers:
#   r13 = s0 cursor (advances by 48 bytes = 6 doubles per cell)
#   r14 = s cursor  (advances by 48 bytes = 6 doubles per cell)
#   r15 = flux cursor (advances by 40 bytes = 5 doubles per face; left face
#         of current cell is r15, right face is r15+40)
#   r12 = remaining cell count

spark_rkupdate:
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12
    mov     %rsi, %r13
    mov     %rdx, %r14
    mov     %rcx, %r15

    # scale = c3*dt/dx
    mulsd   %xmm0, %xmm4
    divsd   %xmm1, %xmm4
    movapd  %xmm4, %xmm10

    movapd  %xmm2, %xmm8
    movapd  %xmm3, %xmm9
    movapd  %xmm5, %xmm11
    movapd  %xmm6, %xmm12

    movsd   .Lhalf(%rip), %xmm13

    test    %r12, %r12
    jle     .Ldone

.Lloop:
    # load s0 cell: density, vx, vy, vz, etot
    movsd   (%r13), %xmm0
    movsd   8(%r13), %xmm1
    movsd   16(%r13), %xmm2
    movsd   24(%r13), %xmm3
    movsd   32(%r13), %xmm4

    # conserved0 = density * (1, vx, vy, vz, etot)
    mulsd   %xmm0, %xmm1
    mulsd   %xmm0, %xmm2
    mulsd   %xmm0, %xmm3
    mulsd   %xmm0, %xmm4

    # multiply by c1
    mulsd   %xmm8, %xmm0
    mulsd   %xmm8, %xmm1
    mulsd   %xmm8, %xmm2
    mulsd   %xmm8, %xmm3
    mulsd   %xmm8, %xmm4

    # load s cell: density, vx, vy, vz, etot
    movsd   (%r14), %xmm5
    movsd   8(%r14), %xmm6
    movsd   16(%r14), %xmm7
    movsd   24(%r14), %xmm14
    movsd   32(%r14), %xmm15

    # conserved_s = density_s * (1, vx, vy, vz, etot)
    mulsd   %xmm5, %xmm6
    mulsd   %xmm5, %xmm7
    mulsd   %xmm5, %xmm14
    mulsd   %xmm5, %xmm15

    # multiply by c2
    mulsd   %xmm9, %xmm5
    mulsd   %xmm9, %xmm6
    mulsd   %xmm9, %xmm7
    mulsd   %xmm9, %xmm14
    mulsd   %xmm9, %xmm15

    # accumulate: val = c1*cons0 + c2*cons_s
    addsd   %xmm5, %xmm0
    addsd   %xmm6, %xmm1
    addsd   %xmm7, %xmm2
    addsd   %xmm14, %xmm3
    addsd   %xmm15, %xmm4

    # subtract scale*(fluxRight - fluxLeft) component by component
    movsd   40(%r15), %xmm5
    subsd   (%r15), %xmm5
    mulsd   %xmm10, %xmm5
    subsd   %xmm5, %xmm0

    movsd   48(%r15), %xmm5
    subsd   8(%r15), %xmm5
    mulsd   %xmm10, %xmm5
    subsd   %xmm5, %xmm1

    movsd   56(%r15), %xmm5
    subsd   16(%r15), %xmm5
    mulsd   %xmm10, %xmm5
    subsd   %xmm5, %xmm2

    movsd   64(%r15), %xmm5
    subsd   24(%r15), %xmm5
    mulsd   %xmm10, %xmm5
    subsd   %xmm5, %xmm3

    movsd   72(%r15), %xmm5
    subsd   32(%r15), %xmm5
    mulsd   %xmm10, %xmm5
    subsd   %xmm5, %xmm4

    # xmm0=val_mass xmm1=val_xmom xmm2=val_ymom xmm3=val_zmom xmm4=val_energy

    maxsd   %xmm11, %xmm0          # newdens

    movapd  %xmm1, %xmm5
    divsd   %xmm0, %xmm5           # newvx

    movapd  %xmm2, %xmm6
    divsd   %xmm0, %xmm6           # newvy

    movapd  %xmm3, %xmm7
    divsd   %xmm0, %xmm7           # newvz

    movapd  %xmm4, %xmm14
    divsd   %xmm0, %xmm14
    maxsd   %xmm12, %xmm14         # newetot

    # speed^2 = vx^2+vy^2+vz^2 using new velocities
    movapd  %xmm5, %xmm15
    mulsd   %xmm5, %xmm15
    movapd  %xmm6, %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm15
    movapd  %xmm7, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm15

    mulsd   %xmm13, %xmm15         # 0.5*speed^2

    movapd  %xmm14, %xmm1
    subsd   %xmm15, %xmm1
    maxsd   %xmm12, %xmm1          # neweint

    movsd   %xmm0, (%r14)
    movsd   %xmm5, 8(%r14)
    movsd   %xmm6, 16(%r14)
    movsd   %xmm7, 24(%r14)
    movsd   %xmm14, 32(%r14)
    movsd   %xmm1, 40(%r14)

    add     $48, %r13
    add     $48, %r14
    add     $40, %r15
    dec     %r12
    jnz     .Lloop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret

    .size   spark_rkupdate, .-spark_rkupdate
