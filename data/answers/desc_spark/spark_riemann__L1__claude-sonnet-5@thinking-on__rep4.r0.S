/* spark_riemann - x86-64 AT&T GNU assembler implementation */

        .section .rodata
        .align 8
.Lhalf:
        .double 0.5

        .text
        .globl spark_riemann
        .type spark_riemann,@function

/* stack scratch offsets (relative to %rsp after prologue) */
.equ RHOL,0
.equ UL,8
.equ VL,16
.equ WL,24
.equ PL,32
.equ GAML,40
.equ REL,48
.equ RHOR,56
.equ UR,64
.equ VR,72
.equ WR,80
.equ PR,88
.equ GAMR,96
.equ RER,104
.equ CL,112
.equ CR,120
.equ SL,128
.equ SR,136
.equ EL,144
.equ ER,152
.equ FL0,160
.equ FL1,168
.equ FL2,176
.equ FL3,184
.equ FL4,192
.equ FR0,200
.equ FR1,208
.equ FR2,216
.equ FR3,224
.equ FR4,232
.equ UL0,240
.equ UL1,248
.equ UL2,256
.equ UL3,264
.equ UL4,272
.equ UR0,280
.equ UR1,288
.equ UR2,296
.equ UR3,304
.equ UR4,312
.equ TINY,320
.equ RES0,328
.equ RES1,336
.equ RES2,344
.equ RES3,352
.equ RES4,360
.equ QS,368
.equ PS,376
.equ SVAL,384
.equ DVAL,392
.equ DIFFK,400
.equ FAC,408
.equ US0,416
.equ US1,424
.equ US2,432
.equ US3,440
.equ US4,448
.equ SCRATCHSZ,480

spark_riemann:
        pushq %rbx
        pushq %rbp
        pushq %r12
        pushq %r13
        pushq %r14
        pushq %r15
        subq $SCRATCHSZ,%rsp

        movq %rdi,%r15          # n
        movq %rsi,%rbx          # qm
        movq %rdx,%r12          # qp
        movq %rcx,%r13          # shock
        movq %r8,%rbp           # hybrid
        movq %r9,%r14           # flux
        movsd %xmm0, TINY(%rsp) # tiny

        xorq %r10,%r10          # f = 0

.Lloop:
        cmpq %r15,%r10
        jg .Ldone

        # ---- load L state (qp cell f-1) ----
        movq %r10,%rax
        imulq $56,%rax
        leaq (%r12,%rax),%r8
        movsd 0(%r8),%xmm0
        movsd %xmm0, RHOL(%rsp)
        movsd 8(%r8),%xmm0
        movsd %xmm0, UL(%rsp)
        movsd 16(%r8),%xmm0
        movsd %xmm0, VL(%rsp)
        movsd 24(%r8),%xmm0
        movsd %xmm0, WL(%rsp)
        movsd 32(%r8),%xmm0
        movsd %xmm0, PL(%rsp)
        movsd 40(%r8),%xmm0
        movsd %xmm0, GAML(%rsp)
        movsd 48(%r8),%xmm0
        movsd %xmm0, REL(%rsp)

        # ---- load R state (qm cell f) ----
        movq %r10,%rax
        addq $1,%rax
        imulq $56,%rax
        leaq (%rbx,%rax),%r9
        movsd 0(%r9),%xmm0
        movsd %xmm0, RHOR(%rsp)
        movsd 8(%r9),%xmm0
        movsd %xmm0, UR(%rsp)
        movsd 16(%r9),%xmm0
        movsd %xmm0, VR(%rsp)
        movsd 24(%r9),%xmm0
        movsd %xmm0, WR(%rsp)
        movsd 32(%r9),%xmm0
        movsd %xmm0, PR(%rsp)
        movsd 40(%r9),%xmm0
        movsd %xmm0, GAMR(%rsp)
        movsd 48(%r9),%xmm0
        movsd %xmm0, RER(%rsp)

        # ---- tiny checks ----
        movsd TINY(%rsp),%xmm10
        xorpd %xmm9,%xmm9

        movsd RHOL(%rsp),%xmm0
        comisd %xmm9,%xmm0
        jbe .LcheckRhoR
        comisd %xmm10,%xmm0
        jae .LcheckRhoR
        jmp .Lzeroflux
.LcheckRhoR:
        movsd RHOR(%rsp),%xmm0
        comisd %xmm9,%xmm0
        jbe .LcheckPL
        comisd %xmm10,%xmm0
        jae .LcheckPL
        jmp .Lzeroflux
.LcheckPL:
        movsd PL(%rsp),%xmm0
        comisd %xmm9,%xmm0
        jbe .LcheckPR
        comisd %xmm10,%xmm0
        jae .LcheckPR
        jmp .Lzeroflux
.LcheckPR:
        movsd PR(%rsp),%xmm0
        comisd %xmm9,%xmm0
        jbe .LtinyOK
        comisd %xmm10,%xmm0
        jae .LtinyOK
        jmp .Lzeroflux
.LtinyOK:

        # ---- cL, cR ----
        movsd PL(%rsp),%xmm0
        mulsd GAML(%rsp),%xmm0
        divsd RHOL(%rsp),%xmm0
        sqrtsd %xmm0,%xmm0
        movsd %xmm0, CL(%rsp)

        movsd PR(%rsp),%xmm0
        mulsd GAMR(%rsp),%xmm0
        divsd RHOR(%rsp),%xmm0
        sqrtsd %xmm0,%xmm0
        movsd %xmm0, CR(%rsp)

        # ---- SL ----
        movsd UL(%rsp),%xmm0
        subsd CL(%rsp),%xmm0
        movsd UR(%rsp),%xmm1
        subsd CR(%rsp),%xmm1
        minsd %xmm1,%xmm0
        movsd %xmm0, SL(%rsp)

        # ---- SR ----
        movsd UL(%rsp),%xmm0
        addsd CL(%rsp),%xmm0
        movsd UR(%rsp),%xmm1
        addsd CR(%rsp),%xmm1
        maxsd %xmm1,%xmm0
        movsd %xmm0, SR(%rsp)

        # ---- EL ----
        movsd UL(%rsp),%xmm0
        mulsd %xmm0,%xmm0
        movsd VL(%rsp),%xmm1
        mulsd %xmm1,%xmm1
        addsd %xmm1,%xmm0
        movsd WL(%rsp),%xmm1
        mulsd %xmm1,%xmm1
        addsd %xmm1,%xmm0
        mulsd RHOL(%rsp),%xmm0
        mulsd .Lhalf(%rip),%xmm0
        addsd REL(%rsp),%xmm0
        movsd %xmm0, EL(%rsp)

        # ---- ER ----
        movsd UR(%rsp),%xmm0
        mulsd %xmm0,%xmm0
        movsd VR(%rsp),%xmm1
        mulsd %xmm1,%xmm1
        addsd %xmm1,%xmm0
        movsd WR(%rsp),%xmm1
        mulsd %xmm1,%xmm1
        addsd %xmm1,%xmm0
        mulsd RHOR(%rsp),%xmm0
        mulsd .Lhalf(%rip),%xmm0
        addsd RER(%rsp),%xmm0
        movsd %xmm0, ER(%rsp)

        # ---- UL, FL ----
        movsd RHOL(%rsp),%xmm0
        movsd %xmm0, UL0(%rsp)
        movsd RHOL(%rsp),%xmm0
        mulsd UL(%rsp),%xmm0
        movsd %xmm0, UL1(%rsp)
        movsd %xmm0, FL0(%rsp)
        movsd RHOL(%rsp),%xmm0
        mulsd VL(%rsp),%xmm0
        movsd %xmm0, UL2(%rsp)
        movsd RHOL(%rsp),%xmm0
        mulsd WL(%rsp),%xmm0
        movsd %xmm0, UL3(%rsp)
        movsd EL(%rsp),%xmm0
        movsd %xmm0, UL4(%rsp)

        movsd UL1(%rsp),%xmm0
        mulsd UL(%rsp),%xmm0
        addsd PL(%rsp),%xmm0
        movsd %xmm0, FL1(%rsp)
        movsd UL1(%rsp),%xmm0
        mulsd VL(%rsp),%xmm0
        movsd %xmm0, FL2(%rsp)
        movsd UL1(%rsp),%xmm0
        mulsd WL(%rsp),%xmm0
        movsd %xmm0, FL3(%rsp)
        movsd EL(%rsp),%xmm0
        addsd PL(%rsp),%xmm0
        mulsd UL(%rsp),%xmm0
        movsd %xmm0, FL4(%rsp)

        # ---- UR, FR ----
        movsd RHOR(%rsp),%xmm0
        movsd %xmm0, UR0(%rsp)
        movsd RHOR(%rsp),%xmm0
        mulsd UR(%rsp),%xmm0
        movsd %xmm0, UR1(%rsp)
        movsd %xmm0, FR0(%rsp)
        movsd RHOR(%rsp),%xmm0
        mulsd VR(%rsp),%xmm0
        movsd %xmm0, UR2(%rsp)
        movsd RHOR(%rsp),%xmm0
        mulsd WR(%rsp),%xmm0
        movsd %xmm0, UR3(%rsp)
        movsd ER(%rsp),%xmm0
        movsd %xmm0, UR4(%rsp)

        movsd UR1(%rsp),%xmm0
        mulsd UR(%rsp),%xmm0
        addsd PR(%rsp),%xmm0
        movsd %xmm0, FR1(%rsp)
        movsd UR1(%rsp),%xmm0
        mulsd VR(%rsp),%xmm0
        movsd %xmm0, FR2(%rsp)
        movsd UR1(%rsp),%xmm0
        mulsd WR(%rsp),%xmm0
        movsd %xmm0, FR3(%rsp)
        movsd ER(%rsp),%xmm0
        addsd PR(%rsp),%xmm0
        mulsd UR(%rsp),%xmm0
        movsd %xmm0, FR4(%rsp)

        # ---- decide HLLE vs HLLC ----
        testq %rbp,%rbp
        jz .Lhllc
        movq %r10,%rax
        imulq $8,%rax
        movq (%r13,%rax),%rax      # shockL = shock[f]
        movq %r10,%rcx
        addq $1,%rcx
        imulq $8,%rcx
        movq (%r13,%rcx),%rcx      # shockR = shock[f+1]
        orq %rcx,%rax
        jz .Lhllc
        jmp .Lhlle

/* ---------------- HLLE ---------------- */
.Lhlle:
        movsd SL(%rsp),%xmm0
        xorpd %xmm1,%xmm1
        comisd %xmm1,%xmm0
        ja .LhlleCopyFL
        movsd SR(%rsp),%xmm0
        comisd %xmm1,%xmm0
        jb .LhlleCopyFR

        movsd SR(%rsp),%xmm2
        movsd SL(%rsp),%xmm3
        movsd %xmm2,%xmm4
        subsd %xmm3,%xmm4            # SR-SL
        movsd %xmm2,%xmm5
        mulsd %xmm3,%xmm5            # SR*SL

        movsd FL0(%rsp),%xmm0
        mulsd %xmm2,%xmm0
        movsd FR0(%rsp),%xmm1
        mulsd %xmm3,%xmm1
        subsd %xmm1,%xmm0
        movsd UR0(%rsp),%xmm1
        subsd UL0(%rsp),%xmm1
        mulsd %xmm5,%xmm1
        addsd %xmm1,%xmm0
        divsd %xmm4,%xmm0
        movsd %xmm0, RES0(%rsp)

        movsd FL1(%rsp),%xmm0
        mulsd %xmm2,%xmm0
        movsd FR1(%rsp),%xmm1
        mulsd %xmm3,%xmm1
        subsd %xmm1,%xmm0
        movsd UR1(%rsp),%xmm1
        subsd UL1(%rsp),%xmm1
        mulsd %xmm5,%xmm1
        addsd %xmm1,%xmm0
        divsd %xmm4,%xmm0
        movsd %xmm0, RES1(%rsp)

        movsd FL2(%rsp),%xmm0
        mulsd %xmm2,%xmm0
        movsd FR2(%rsp),%xmm1
        mulsd %xmm3,%xmm1
        subsd %xmm1,%xmm0
        movsd UR2(%rsp),%xmm1
        subsd UL2(%rsp),%xmm1
        mulsd %xmm5,%xmm1
        addsd %xmm1,%xmm0
        divsd %xmm4,%xmm0
        movsd %xmm0, RES2(%rsp)

        movsd FL3(%rsp),%xmm0
        mulsd %xmm2,%xmm0
        movsd FR3(%rsp),%xmm1
        mulsd %xmm3,%xmm1
        subsd %xmm1,%xmm0
        movsd UR3(%rsp),%xmm1
        subsd UL3(%rsp),%xmm1
        mulsd %xmm5,%xmm1
        addsd %xmm1,%xmm0
        divsd %xmm4,%xmm0
        movsd %xmm0, RES3(%rsp)

        movsd FL4(%rsp),%xmm0
        mulsd %xmm2,%xmm0
        movsd FR4(%rsp),%xmm1
        mulsd %xmm3,%xmm1
        subsd %xmm1,%xmm0
        movsd UR4(%rsp),%xmm1
        subsd UL4(%rsp),%xmm1
        mulsd %xmm5,%xmm1
        addsd %xmm1,%xmm0
        divsd %xmm4,%xmm0
        movsd %xmm0, RES4(%rsp)

        jmp .Lstore

.LhlleCopyFL:
        movsd FL0(%rsp),%xmm0
        movsd %xmm0, RES0(%rsp)
        movsd FL1(%rsp),%xmm0
        movsd %xmm0, RES1(%rsp)
        movsd FL2(%rsp),%xmm0
        movsd %xmm0, RES2(%rsp)
        movsd FL3(%rsp),%xmm0
        movsd %xmm0, RES3(%rsp)
        movsd FL4(%rsp),%xmm0
        movsd %xmm0, RES4(%rsp)
        jmp .Lstore

.LhlleCopyFR:
        movsd FR0(%rsp),%xmm0
        movsd %xmm0, RES0(%rsp)
        movsd FR1(%rsp),%xmm0
        movsd %xmm0, RES1(%rsp)
        movsd FR2(%rsp),%xmm0
        movsd %xmm0, RES2(%rsp)
        movsd FR3(%rsp),%xmm0
        movsd %xmm0, RES3(%rsp)
        movsd FR4(%rsp),%xmm0
        movsd %xmm0, RES4(%rsp)
        jmp .Lstore

/* ---------------- HLLC ---------------- */
.Lhllc:
        movsd SL(%rsp),%xmm0
        xorpd %xmm1,%xmm1
        comisd %xmm1,%xmm0
        jae .LhllcCopyFL
        jmp .LhllcCalc

.LhllcCopyFL:
        movsd FL0(%rsp),%xmm0
        movsd %xmm0, RES0(%rsp)
        movsd FL1(%rsp),%xmm0
        movsd %xmm0, RES1(%rsp)
        movsd FL2(%rsp),%xmm0
        movsd %xmm0, RES2(%rsp)
        movsd FL3(%rsp),%xmm0
        movsd %xmm0, RES3(%rsp)
        movsd FL4(%rsp),%xmm0
        movsd %xmm0, RES4(%rsp)
        jmp .Lstore

.LhllcCalc:
        movsd SR(%rsp),%xmm0
        subsd UR(%rsp),%xmm0
        movsd RHOR(%rsp),%xmm1
        mulsd %xmm0,%xmm1            # termR

        movsd SL(%rsp),%xmm2
        subsd UL(%rsp),%xmm2
        movsd RHOL(%rsp),%xmm3
        mulsd %xmm2,%xmm3            # termL

        movsd UR(%rsp),%xmm4
        mulsd %xmm1,%xmm4            # uR*termR
        movsd UL(%rsp),%xmm5
        mulsd %xmm3,%xmm5            # uL*termL
        subsd %xmm5,%xmm4
        addsd PL(%rsp),%xmm4
        subsd PR(%rsp),%xmm4         # numerator

        movsd %xmm1,%xmm6
        subsd %xmm3,%xmm6            # denom = termR-termL

        divsd %xmm6,%xmm4            # qs
        movsd %xmm4, QS(%rsp)

        movsd %xmm4,%xmm7
        subsd UL(%rsp),%xmm7
        mulsd %xmm3,%xmm7
        addsd PL(%rsp),%xmm7
        movsd %xmm7, PS(%rsp)

        xorpd %xmm8,%xmm8
        comisd %xmm8,%xmm4
        jae .LhllcKisL
        movsd SR(%rsp),%xmm9
        comisd %xmm8,%xmm9
        jae .LhllcKisR
        jmp .LhllcCopyFR

.LhllcKisL:
        xorq %rax,%rax
        movsd SL(%rsp),%xmm10
        jmp .LhllcFinish
.LhllcKisR:
        movq $1,%rax
        movsd SR(%rsp),%xmm10

.LhllcFinish:
        movsd %xmm10, SVAL(%rsp)
        movq %rax,%rcx
        imulq $56,%rcx               # stateOff
        movq %rax,%rdx
        imulq $8,%rdx
        addq $144,%rdx                # Eoff
        movq %rax,%r8
        imulq $40,%r8
        addq $160,%r8                  # FOff
        movq %rax,%r9
        imulq $40,%r9
        addq $240,%r9                  # UOff

        movsd SVAL(%rsp),%xmm0
        subsd QS(%rsp),%xmm0
        movsd %xmm0, DVAL(%rsp)        # d

        movsd SVAL(%rsp),%xmm1
        subsd 8(%rsp,%rcx),%xmm1
        movsd %xmm1, DIFFK(%rsp)       # diffK

        movsd (%rsp,%rcx),%xmm2
        mulsd %xmm1,%xmm2
        divsd %xmm0,%xmm2
        movsd %xmm2, FAC(%rsp)         # fac

        movsd %xmm2, US0(%rsp)
        movsd %xmm2,%xmm3
        mulsd QS(%rsp),%xmm3
        movsd %xmm3, US1(%rsp)
        movsd %xmm2,%xmm3
        mulsd 16(%rsp,%rcx),%xmm3
        movsd %xmm3, US2(%rsp)
        movsd %xmm2,%xmm3
        mulsd 24(%rsp,%rcx),%xmm3
        movsd %xmm3, US3(%rsp)

        movsd (%rsp,%rdx),%xmm3
        mulsd DIFFK(%rsp),%xmm3
        movsd PS(%rsp),%xmm5
        mulsd QS(%rsp),%xmm5
        addsd %xmm5,%xmm3
        movsd 32(%rsp,%rcx),%xmm5
        mulsd 8(%rsp,%rcx),%xmm5
        subsd %xmm5,%xmm3
        divsd DVAL(%rsp),%xmm3
        movsd %xmm3, US4(%rsp)

        movsd US0(%rsp),%xmm0
        subsd (%rsp,%r9),%xmm0
        mulsd SVAL(%rsp),%xmm0
        addsd (%rsp,%r8),%xmm0
        movsd %xmm0, RES0(%rsp)

        movsd US1(%rsp),%xmm0
        subsd 8(%rsp,%r9),%xmm0
        mulsd SVAL(%rsp),%xmm0
        addsd 8(%rsp,%r8),%xmm0
        movsd %xmm0, RES1(%rsp)

        movsd US2(%rsp),%xmm0
        subsd 16(%rsp,%r9),%xmm0
        mulsd SVAL(%rsp),%xmm0
        addsd 16(%rsp,%r8),%xmm0
        movsd %xmm0, RES2(%rsp)

        movsd US3(%rsp),%xmm0
        subsd 24(%rsp,%r9),%xmm0
        mulsd SVAL(%rsp),%xmm0
        addsd 24(%rsp,%r8),%xmm0
        movsd %xmm0, RES3(%rsp)

        movsd US4(%rsp),%xmm0
        subsd 32(%rsp,%r9),%xmm0
        mulsd SVAL(%rsp),%xmm0
        addsd 32(%rsp,%r8),%xmm0
        movsd %xmm0, RES4(%rsp)

        jmp .Lstore

.LhllcCopyFR:
        movsd FR0(%rsp),%xmm0
        movsd %xmm0, RES0(%rsp)
        movsd FR1(%rsp),%xmm0
        movsd %xmm0, RES1(%rsp)
        movsd FR2(%rsp),%xmm0
        movsd %xmm0, RES2(%rsp)
        movsd FR3(%rsp),%xmm0
        movsd %xmm0, RES3(%rsp)
        movsd FR4(%rsp),%xmm0
        movsd %xmm0, RES4(%rsp)
        jmp .Lstore

.Lzeroflux:
        xorpd %xmm0,%xmm0
        movsd %xmm0, RES0(%rsp)
        movsd %xmm0, RES1(%rsp)
        movsd %xmm0, RES2(%rsp)
        movsd %xmm0, RES3(%rsp)
        movsd %xmm0, RES4(%rsp)
        jmp .Lstore

.Lstore:
        movq %r10,%rax
        imulq $40,%rax
        leaq (%r14,%rax),%r11
        movsd RES0(%rsp),%xmm0
        movsd %xmm0, 0(%r11)
        movsd RES1(%rsp),%xmm0
        movsd %xmm0, 8(%r11)
        movsd RES2(%rsp),%xmm0
        movsd %xmm0, 16(%r11)
        movsd RES3(%rsp),%xmm0
        movsd %xmm0, 24(%r11)
        movsd RES4(%rsp),%xmm0
        movsd %xmm0, 32(%r11)

        incq %r10
        jmp .Lloop

.Ldone:
        addq $SCRATCHSZ,%rsp
        popq %r15
        popq %r14
        popq %r13
        popq %r12
        popq %rbp
        popq %rbx
        ret

        .size spark_riemann,.-spark_riemann
